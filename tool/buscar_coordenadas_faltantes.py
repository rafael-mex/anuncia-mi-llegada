#!/usr/bin/env python3
"""Resuelve las coordenadas faltantes de estaciones en fases.

NO modifica la base SQLite: escribe un archivo de overrides
(`tool/coordenadas_overrides.json`) y un CSV de revisión
(`tool/coordenadas_revision.csv`) para que una persona valide las propuestas.
Las coincidencias de confianza baja quedan solo en el CSV (no en los overrides).

Fases (en orden):
  0. Limpieza: quita la entrada espuria "trolebús elevado" de la Línea 10 del
     Trolebús en los JSON fuente (con respaldo .bak).
  1. Local, sin red:
     a. Cruza las paradas de Trolebús faltantes contra
        `ubicaciones_trolebus.geojson` por similitud de nombre.
     b. Cruza contra las paradas de RTP/Corredores por similitud de nombre
        dentro de un radio cercano al trazo de cada línea.
  2. Overpass (OpenStreetMap): relaciones de ruta de Trolebús, Mexibús,
     Mexicable y Tren Suburbano (incluido el ramal AIFA); cubre así las líneas
     metropolitanas y las paradas de Trolebús que sigan en NULL.

El emparejamiento por nombre es conservador: exige que coincidan los números y
los números romanos, y para nombres compuestos ("Avenida Revolución - La Paz")
que coincidan todas sus partes significativas.

Pipeline completo para regenerar la base con estas coordenadas:
    python3 tool/build_movilidad_db.py
    sqlite3 assets/data/db/movilidadIntegrada.db < tool/agregar_linea_0_trolebus.sql
    python3 tool/ordenar_y_renombrar_lineas.py
    python3 tool/aplicar_overrides_coordenadas.py

Uso:
    python3 tool/buscar_coordenadas_faltantes.py [--phases 0,1,2] [--limit N]
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import os
import re
import sqlite3
import ssl
import sys
import time
import unicodedata
import urllib.parse
import urllib.request

ROOT = os.environ.get("MOVILIDAD_ROOT") or os.path.dirname(
    os.path.dirname(os.path.abspath(__file__))
)
DB = os.path.join(ROOT, "assets", "data", "db", "movilidadIntegrada.db")
JSON_BASE = os.environ.get("MOVILIDAD_JSON_DIR") or os.path.join(
    os.path.dirname(ROOT), "json_y_geojson"
)
TROLEBUS_GEOJSON = os.path.join(JSON_BASE, "ubicaciones_trolebus.geojson")
OVERRIDES_OUT = os.path.join(ROOT, "tool", "coordenadas_overrides.json")
REVIEW_OUT = os.path.join(ROOT, "tool", "coordenadas_revision.csv")

JSON_FILES = [
    "movilidadIntegrada.JSON",
    "movilidadIntegrada_SIG.JSON",
    "movilidadIntegrada_SNL.JSON",
    "movilidadIntegrada_Ambos.JSON",
]
SPURIOUS_NAME = "trolebús elevado"
TROLEBUS_L10 = "Línea 10 (Santa Marta a Constitución de 1917)"

# Umbrales de similitud de nombre y radio de búsqueda espacial.
GEO_SIM = 0.90
RTP_SIM = 0.85
RADIUS_KM = 1.5

# Fase 2: redes metropolitanas que se consultan en Overpass.
# Fase 2: se consultan en Overpass las relaciones de ruta de estos sistemas.
# (nombre_regex, exclusión_regex) por sistema. La exclusión evita que, p. ej.,
# el ramal AIFA del Mexibús contamine el pool del Tren Suburbano.
OVERPASS_QUERIES = {
    "Trolebús": (r"Trolebús|Trolebus", None),
    "Mexibús": (r"Mexibús|Mexibus", None),
    "Mexicable": (r"Mexicable", None),
    "Tren Suburbano": (r"Suburbano|AIFA|Valle de México", r"Mexib"),
}
# Transporte de la BD -> sistema de OSM.
SYSTEM_OF_TRANSPORT = {
    "Trolebús": "Trolebús",
    "Mexibús": "Mexibús",
    "Mexicable": "Mexicable",
    "Trenes del Valle de México": "Tren Suburbano",
}
OVERPASS_BBOX = "19.10,-99.50,20.10,-98.60"

ENDPOINTS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
]
USER_AGENT = "anuncia-mi-llegada/1.0 (backfill de coordenadas; rmdeveloper)"


# --------------------------------------------------------------------------- #
# Utilidades
# --------------------------------------------------------------------------- #
# Abreviaturas frecuentes en los nombres de paradas -> forma desarrollada, para
# que "Sta. Cruz" y "Santa Cruz" se consideren el mismo nombre.
ABBREV = {
    "av": "avenida",
    "blvd": "boulevard",
    "blvrd": "boulevard",
    "cda": "cerrada",
    "prol": "prolongacion",
    "ctra": "carretera",
    "gral": "general",
    "sta": "santa",
    "sto": "santo",
    "dr": "doctor",
    "dra": "doctora",
    "ing": "ingeniero",
    "lic": "licenciado",
    "arq": "arquitecto",
    "prof": "profesor",
    "profr": "profesor",
    "esq": "esquina",
    "col": "colonia",
    "fracc": "fraccionamiento",
    "num": "numero",
    "no": "numero",
}

# Palabras que no aportan identidad (tipo de vía, artículos, conectores). Se
# ignoran al comparar nombres para no confundir "Avenida Revolución - La Paz"
# con "Revolución".
STOPWORDS = {
    "avenida",
    "calle",
    "metro",
    "terminal",
    "de",
    "del",
    "la",
    "las",
    "los",
    "el",
    "y",
    "e",
    "numero",
    "prolongacion",
    "boulevard",
    "cerrada",
    "esquina",
    "colonia",
    "circuito",
    "interior",
    "puente",
    "glorieta",
    "and",
    "con",
    "por",
    "al",
    "en",
}


def norm(value: str) -> str:
    value = unicodedata.normalize("NFKD", value).encode("ascii", "ignore").decode()
    words = re.sub(r"[^a-z0-9]+", " ", value.lower()).split()
    return " ".join(ABBREV.get(w, w) for w in words)


def tokens(value: str) -> set[str]:
    return {t for t in norm(value).split() if len(t) > 1}


def significant(value: str) -> set[str]:
    """Tokens con carga semántica (sin artículos ni tipo de vía)."""
    return {t for t in tokens(value) if t not in STOPWORDS}


def numbers(value: str) -> set[str]:
    """Números "cortos" (n.º de calle, línea); ignora números de portal largos."""
    return {d for d in re.findall(r"\d+", norm(value)) if len(d) <= 3}


def sim(a: str, b: str) -> float:
    import difflib

    return difflib.SequenceMatcher(None, norm(a), norm(b)).ratio()


ROMAN = {"i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x"}


def romans(value: str) -> set[str]:
    return {t for t in norm(value).split() if t in ROMAN}


def coverage(query: str, candidate: str) -> float:
    """Fracción de tokens significativos de `query` presentes en `candidate`."""
    sig_q, sig_c = significant(query), significant(candidate)
    if not sig_q:
        return 0.0
    return len(sig_q & sig_c) / len(sig_q)


def confidence_of(query: str, candidate: str) -> str:
    if norm(query) == norm(candidate) or coverage(query, candidate) >= 1.0:
        return "alta"
    if coverage(query, candidate) >= 0.8:
        return "media"
    return "baja"


def is_name_match(query: str, candidate: str, threshold: float) -> bool:
    """¿`candidate` es (muy probablemente) la misma parada que `query`?

    Deliberadamente conservador para no inventar ubicaciones:
      * si los números no coinciden, se rechaza ("Calle 2" vs "Calle 28");
      * si los números romanos de ambos difieren, se rechaza ("Cuitláhuac II"
        vs "Cuitláhuac I");
      * un nombre de una sola palabra solo casa si es distintiva y el candidato
        no añade conceptos ajenos ("Calle 10" no casa con "Eje 10");
      * los nombres compuestos ("Avenida Revolución - La Paz") solo se aceptan
        por similitud si coinciden sus partes significativas.
    """
    if norm(query) == norm(candidate):
        return True
    if numbers(query) != numbers(candidate):
        return False
    rq, rc = romans(query), romans(candidate)
    if rq and rc and rq != rc:
        return False

    sig_q = significant(query)
    if len(sig_q) >= 2:
        return coverage(query, candidate) >= 0.8 or sim(query, candidate) >= threshold
    if len(sig_q) == 1:
        (token,) = sig_q
        if token.isdigit():
            return False
        return (
            len(token) >= 5
            and token in significant(candidate)
            and len(significant(candidate)) <= 2
        )
    return False


def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def _ssl_context() -> ssl.SSLContext:
    candidates = []
    try:
        import certifi  # type: ignore

        candidates.append(certifi.where())
    except Exception:  # noqa: BLE001
        pass
    candidates += ["/etc/ssl/cert.pem", "/usr/local/etc/openssl@3/cert.pem"]
    for path in candidates:
        if path and os.path.exists(path):
            return ssl.create_default_context(cafile=path)
    return ssl.create_default_context()


_SSL_CONTEXT = _ssl_context()


# --------------------------------------------------------------------------- #
# Carga de datos
# --------------------------------------------------------------------------- #
class Missing:
    __slots__ = ("transport", "station", "lines")

    def __init__(self, transport: str, station: str):
        self.transport = transport
        self.station = station
        self.lines: set[str] = set()

    @property
    def key(self):
        return (self.transport, self.station)


def load_missing(con: sqlite3.Connection) -> dict[tuple[str, str], Missing]:
    rows = con.execute(
        """
        SELECT DISTINCT s.system_label AS transport, s.name AS station, l.name AS line
        FROM stations s
        JOIN line_stops ls ON ls.station_id = s.id
        JOIN lines l ON l.id = ls.line_id
        WHERE (s.lat IS NULL OR s.lon IS NULL) AND s.system_label IS NOT NULL
        """
    ).fetchall()
    result: dict[tuple[str, str], Missing] = {}
    for r in rows:
        item = result.setdefault(
            (r["transport"], r["station"]), Missing(r["transport"], r["station"])
        )
        item.lines.add(r["line"])
    return result


def load_ordered_stops(con: sqlite3.Connection):
    """Paradas ordenadas por (line_id, direction): (line_name, transport, name, lat, lon)."""
    rows = con.execute(
        """
        SELECT l.id AS line_id, l.name AS line_name, t.name AS transport,
               ls.direction AS direction, ls.stop_sequence AS seq,
               s.name AS name, s.lat AS lat, s.lon AS lon
        FROM line_stops ls
        JOIN lines l ON l.id = ls.line_id
        JOIN transports t ON t.id = l.transport_id
        JOIN stations s ON s.id = ls.station_id
        ORDER BY l.id, ls.direction, ls.stop_sequence
        """
    ).fetchall()
    grouped: dict[tuple[int, int], list[sqlite3.Row]] = {}
    for r in rows:
        grouped.setdefault((r["line_id"], r["direction"]), []).append(r)
    return grouped


def load_geojson_names(path: str):
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
    pool = []
    for feature in data["features"]:
        props = feature["properties"]
        lon, lat = feature["geometry"]["coordinates"][:2]
        pool.append((props.get("NOMBRE", ""), lat, lon, props.get("LINEA", "")))
    return pool


def load_rtp_corredores(con: sqlite3.Connection):
    rows = con.execute(
        """
        SELECT name, lat, lon FROM stations
        WHERE system_label IN ('RTP', 'Corredores Concesionados')
          AND lat IS NOT NULL AND lon IS NOT NULL
        """
    ).fetchall()
    return [(r["name"], r["lat"], r["lon"]) for r in rows]


# --------------------------------------------------------------------------- #
# Fase 0: limpieza
# --------------------------------------------------------------------------- #
def clean_spurious() -> int:
    """Quita 'trolebús elevado' de la Línea 10 del Trolebús en los JSON fuente."""
    removed = 0
    for filename in JSON_FILES:
        path = os.path.join(JSON_BASE, filename)
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
        line = data.get("Trolebús", {}).get(TROLEBUS_L10)
        if not isinstance(line, list):
            continue
        filtered = [
            entry
            for entry in line
            if not (isinstance(entry, str) and norm(entry) == norm(SPURIOUS_NAME))
        ]
        if len(filtered) != len(line):
            backup = path + ".bak"
            if not os.path.exists(backup):
                with open(backup, "w", encoding="utf-8") as handle:
                    json.dump(data, handle, ensure_ascii=False, indent=2)
            data["Trolebús"][TROLEBUS_L10] = filtered
            with open(path, "w", encoding="utf-8") as handle:
                json.dump(data, handle, ensure_ascii=False, indent=2)
            removed += 1
            print(f"  limpieza: '{SPURIOUS_NAME}' quitado de {filename}")
    return removed


# --------------------------------------------------------------------------- #
# Fase 1: coincidencias locales
# --------------------------------------------------------------------------- #
def interpolate(ordered: list[sqlite3.Row], index: int):
    """Posición aproximada de la parada `index` a partir de sus vecinas resueltas."""
    prev = next_ = None
    for j in range(index - 1, -1, -1):
        if ordered[j]["lat"] is not None and ordered[j]["lon"] is not None:
            prev = j
            break
    for j in range(index + 1, len(ordered)):
        if ordered[j]["lat"] is not None and ordered[j]["lon"] is not None:
            next_ = j
            break
    if prev is None and next_ is None:
        return None
    if prev is None:
        return ordered[next_]["lat"], ordered[next_]["lon"]
    if next_ is None:
        return ordered[prev]["lat"], ordered[prev]["lon"]
    f = (index - prev) / (next_ - prev)
    lat = ordered[prev]["lat"] + f * (ordered[next_]["lat"] - ordered[prev]["lat"])
    lon = ordered[prev]["lon"] + f * (ordered[next_]["lon"] - ordered[prev]["lon"])
    return lat, lon


def match_pool(query: str, pool, threshold: float, trace=None, radius_km=None):
    """Mejor coincidencia de nombre en `pool` (opcionalmente filtrada por radio)."""
    best = None
    for name, lat, lon, *rest in pool:
        if not is_name_match(query, name, threshold):
            continue
        dist = None
        if trace is not None and radius_km is not None:
            dist = haversine_km(trace[0], trace[1], lat, lon)
            if dist > radius_km:
                continue
        candidate = (
            sim(query, name),
            coverage(query, name),
            -(dist if dist is not None else 0.0),
            name,
            lat,
            lon,
            dist,
        )
        if best is None or candidate > best:
            best = candidate
    return best


def phase1(con, missing, geojson_pool, rtp_pool):
    """Devuelve {(transport, station): (lat, lon, fase, fuente, confianza, detalle)}."""
    resolved = {}
    ordered = load_ordered_stops(con)

    # 1a. Trolebús contra el GeoJSON de Trolebús.
    for (transport, station), item in missing.items():
        if transport != "Trolebús":
            continue
        match = match_pool(station, geojson_pool, GEO_SIM)
        if match:
            score, _, _, name, lat, lon, _ = match
            conf = confidence_of(station, name)
            resolved[item.key] = (lat, lon, "1a", "trolebus.geojson", conf,
                                  f"{name} (sim {score:.2f})")

    # 1b. Trolebús restante contra RTP/Corredores dentro del radio del trazo.
    for (transport, station), item in missing.items():
        if transport != "Trolebús" or item.key in resolved:
            continue
        trace = None
        for (line_id, direction), rows in ordered.items():
            if rows[0]["transport"] != "Trolebús" or line_name(rows) not in item.lines:
                continue
            known = sum(1 for r in rows if r["lat"] is not None and r["lon"] is not None)
            # El radio solo es fiable si hay al menos 2 puntos resueltos que
            # permitan interpolar la posición de la parada.
            if known < 2:
                continue
            for index, row in enumerate(rows):
                if row["name"] != station:
                    continue
                point = interpolate(rows, index)
                if point:
                    trace = point
                    break
            if trace:
                break
        match = match_pool(station, rtp_pool, RTP_SIM, trace=trace, radius_km=RADIUS_KM)
        if match:
            score, _, _, name, lat, lon, dist = match
            conf = confidence_of(station, name)
            dist_txt = f"{dist:.2f} km, " if dist is not None else "sin trazo, "
            resolved[item.key] = (lat, lon, "1b", "RTP/Corredores", conf,
                                  f"{name} ({dist_txt}sim {score:.2f})")
    return resolved


def line_name(rows: list[sqlite3.Row]) -> str:
    return rows[0]["line_name"]


# --------------------------------------------------------------------------- #
# Fase 2: Overpass
# --------------------------------------------------------------------------- #
def overpass(query: str, retries: int = 4):
    for attempt in range(retries):
        for endpoint in ENDPOINTS:
            try:
                data = urllib.parse.urlencode({"data": query}).encode()
                request = urllib.request.Request(
                    endpoint,
                    data=data,
                    headers={"User-Agent": USER_AGENT, "Accept": "application/json"},
                )
                with urllib.request.urlopen(
                    request, timeout=180, context=_SSL_CONTEXT
                ) as response:
                    return json.loads(response.read().decode("utf-8"))
            except Exception as exc:  # noqa: BLE001
                print(f"    overpass {endpoint.split('/')[2]}: {exc}", file=sys.stderr)
                time.sleep(1.5)
        time.sleep(2 ** attempt)
    return None


def overpass_stop_pool(name_regex: str, exclude_regex: str | None = None):
    """Paradas (nombre, lat, lon) de las relaciones de ruta cuyo nombre casa.

    Se obtienen las relaciones por nombre (el tag `network` es inconsistente en
    OSM) y, con `node(r)`, únicamente sus nodos miembro (las paradas), evitando
    descargar la geometría de las vías.
    """
    query = (
        f"[out:json][timeout:180];"
        f"("
        f'rel["type"="route"]["name"~"{name_regex}",i]({OVERPASS_BBOX});'
        f'rel["type"="route"]["network"~"{name_regex}",i]({OVERPASS_BBOX});'
        f");"
        f"out body;"
        f"node(r);"
        f"out body;"
    )
    data = overpass(query)
    if not data:
        return None
    elements = data.get("elements", [])
    nodes = {e["id"]: e for e in elements if e["type"] == "node"}
    exclude = re.compile(exclude_regex, re.I) if exclude_regex else None
    pool = []
    seen: set[tuple[str, float, float]] = set()
    for element in elements:
        if element["type"] != "relation":
            continue
        rel_name = (element.get("tags") or {}).get("name", "")
        if exclude and exclude.search(rel_name):
            continue
        for member in element.get("members", []):
            if member["type"] != "node":
                continue
            node = nodes.get(member["ref"])
            if not node or "lat" not in node:
                continue
            name = (node.get("tags") or {}).get("name")
            if not name:
                continue
            key = (name, node["lat"], node["lon"])
            if key in seen:
                continue
            seen.add(key)
            pool.append((name, node["lat"], node["lon"], element.get("id")))
    return pool


def phase2(con, missing, resolved, queries):
    """Completa por Overpass las líneas metropolitanas y el Trolebús restante."""
    pools: dict[str, list] = {}
    for system, (regex, exclude) in queries.items():
        print(f"  overpass: obteniendo paradas de '{system}'…")
        pool = overpass_stop_pool(regex, exclude)
        if pool is None:
            print(f"  overpass: sin respuesta para '{system}'")
            pools[system] = []
        else:
            print(f"  overpass: {len(pool)} paradas de '{system}'")
            pools[system] = pool

    for (transport, station), item in missing.items():
        if item.key in resolved:
            continue
        system = SYSTEM_OF_TRANSPORT.get(transport)
        if system is None:
            continue
        pool = pools.get(system) or []
        match = match_pool(station, pool, RTP_SIM) if pool else None
        if match:
            score, _, _, name, lat, lon, _ = match
            conf = confidence_of(station, name)
            resolved[item.key] = (lat, lon, "2", f"OSM/{system}", conf,
                                  f"{name} (sim {score:.2f})")
    return resolved


# --------------------------------------------------------------------------- #
# Salida
# --------------------------------------------------------------------------- #
def write_outputs(resolved, missing):
    overrides: dict[str, dict[str, list[float]]] = {}
    for (transport, station), value in resolved.items():
        lat, lon, _, _, conf, _ = value
        # Solo se aplican las coincidencias de confianza alta/media; las de
        # confianza baja quedan únicamente en el CSV para revisión humana.
        if conf == "baja":
            continue
        overrides.setdefault(transport, {})[station] = [
            round(lat, 6),
            round(lon, 6),
        ]
    with open(OVERRIDES_OUT, "w", encoding="utf-8") as handle:
        json.dump(overrides, handle, ensure_ascii=False, indent=2, sort_keys=True)
        handle.write("\n")

    with open(REVIEW_OUT, "w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(
            [
                "transporte",
                "estacion",
                "lineas",
                "lat",
                "lon",
                "fase",
                "fuente",
                "confianza",
                "detalle",
            ]
        )
        for (transport, station), item in sorted(missing.items()):
            if item.key in resolved:
                lat, lon, phase, source, conf, detail = resolved[item.key]
                writer.writerow(
                    [transport, station, "; ".join(sorted(item.lines)),
                     f"{lat:.6f}", f"{lon:.6f}", phase, source, conf, detail]
                )
            else:
                writer.writerow(
                    [transport, station, "; ".join(sorted(item.lines)),
                     "", "", "", "", "sin_resultado", ""]
                )
    print(f"\nOverrides: {OVERRIDES_OUT}")
    print(f"Revisión:  {REVIEW_OUT}")


# --------------------------------------------------------------------------- #
# main
# --------------------------------------------------------------------------- #
def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default=DB)
    parser.add_argument("--phases", default="0,1,2")
    parser.add_argument("--limit", type=int, default=0)
    args = parser.parse_args()

    phases = {p.strip() for p in args.phases.split(",") if p.strip()}
    if not os.path.exists(args.db):
        print(f"No existe la base: {args.db}", file=sys.stderr)
        return 1

    if "0" in phases:
        print("Fase 0: limpieza de entradas espurias")
        clean_spurious()

    con = sqlite3.connect(args.db)
    con.row_factory = sqlite3.Row
    missing = load_missing(con)
    # La entrada espuria ya se limpia; no buscamos coordenadas para ella.
    missing = {
        key: item
        for key, item in missing.items()
        if norm(item.station) != norm(SPURIOUS_NAME)
    }
    if args.limit:
        missing = dict(list(missing.items())[: args.limit])

    by_transport: dict[str, int] = {}
    for item in missing.values():
        by_transport[item.transport] = by_transport.get(item.transport, 0) + 1
    print(f"\nEstaciones sin ubicación: {len(missing)} {by_transport}")

    resolved: dict[tuple[str, str], tuple] = {}

    if "1" in phases:
        print("\nFase 1: coincidencias locales (GeoJSON Trolebús + RTP/Corredores)")
        geojson_pool = load_geojson_names(TROLEBUS_GEOJSON)
        rtp_pool = load_rtp_corredores(con)
        print(f"  geojson Trolebús: {len(geojson_pool)} | RTP/Corredores: {len(rtp_pool)}")
        resolved = phase1(con, missing, geojson_pool, rtp_pool)
        print(f"  resueltas en fase 1: {len(resolved)}")

    if "2" in phases:
        print("\nFase 2: Overpass (OSM) para líneas metropolitanas y Trolebús restante")
        resolved = phase2(con, missing, resolved, OVERPASS_QUERIES)
        print(f"  resueltas acumuladas: {len(resolved)}")

    con.close()
    write_outputs(resolved, missing)

    conf_count: dict[str, int] = {}
    for value in resolved.values():
        conf_count[value[4]] = conf_count.get(value[4], 0) + 1
    applied = sum(n for c, n in conf_count.items() if c != "baja")
    done = len(resolved)
    print(f"\nResueltas: {done}/{len(missing)}  ·  pendientes: {len(missing) - done}")
    print(f"Por confianza: {conf_count}  ·  se aplican al override: {applied}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
