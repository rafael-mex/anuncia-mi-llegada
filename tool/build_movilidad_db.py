#!/usr/bin/env python3
"""Construye assets/data/db/movilidadIntegrada.db a partir de los JSON/GeoJSON.

Uso:
    python3 tool/build_movilidad_db.py [salida.db] [--old-db ruta.db]

Si existe la base anterior (por defecto, la misma ruta de salida), se usa como
fuente complementaria para:
  * conservar RTP y Corredores Concesionados (no están en los JSON/GeoJSON);
  * conservar coordenadas/identidad de paradas ya resueltas;
  * conservar correcciones editoriales de metadatos.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sqlite3
import unicodedata

ROOT = os.environ.get("MOVILIDAD_ROOT") or os.path.dirname(
    os.path.dirname(os.path.abspath(__file__))
)
BASE = os.path.join(ROOT, "assets", "data")
TARGET = os.path.join(BASE, "db", "movilidadIntegrada.db")
# Coordenadas resueltas por tool/buscar_coordenadas_faltantes.py. Son
# autoritativas: se aplican aunque la BD anterior tuviera la parada con lat/lon
# NULL, y no se pierden al regenerar.
OVERRIDES_PATH = os.environ.get("MOVILIDAD_OVERRIDES") or os.path.join(
    ROOT, "tool", "coordenadas_overrides.json"
)
# Los JSON/GeoJSON viven fuera del proyecto, en una carpeta hermana.
JSON_BASE = os.environ.get("MOVILIDAD_JSON_DIR") or os.path.join(
    os.path.dirname(ROOT), "json_y_geojson"
)

JSON_MAIN = "movilidadIntegrada.JSON"
JSON_VARIANTS = [
    ("movilidadIntegrada.JSON", 1),
    ("movilidadIntegrada_SIG.JSON", 1),
    ("movilidadIntegrada_SNL.JSON", 0),
    ("movilidadIntegrada_Ambos.JSON", 0),
]
GEOJSON = {
    "Metro": "ubicaciones_metro.geojson",
    "Metrobús": "ubicaciones_metrobus.geojson",
    "Trolebús": "ubicaciones_trolebus.geojson",
    "Cablebús": "ubicaciones_cablebus.geojson",
    "Tren Ligero": "ubicaciones_tren_ligero.geojson",
}
CATEGORIES = {
    "Metro": "METRO",
    "Metrobús": "METROBÚS",
    "Trolebús": "TROLEBÚS",
    "Tren Ligero": "TREN LIGERO",
    "Cablebús": "CABLEBÚS",
    "Mexibús": "MEXÍBUS",
    "Mexicable": "MEXICABLE",
    "Trenes del Valle de México": "TRENES V.M",
    "Pumabús": "PUMABÚS",
    "RTP": "RTP",
    "Corredores Concesionados": "CORREDORES",
}
EXTERNAL_TRANSPORTS = {"RTP", "Corredores Concesionados"}
EXTERNAL_IDS = (10, 11)

SCHEMA = """
PRAGMA foreign_keys=ON;
CREATE TABLE transports (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    category_code TEXT NOT NULL,
    has_avenues INTEGER NOT NULL
);
CREATE TABLE lines (
    id INTEGER PRIMARY KEY,
    transport_id INTEGER NOT NULL,
    name TEXT NOT NULL,
    message_name TEXT NOT NULL,
    is_symmetric INTEGER NOT NULL,
    dir_0_label TEXT,
    dir_1_label TEXT,
    FOREIGN KEY (transport_id) REFERENCES transports(id)
);
CREATE TABLE avenues (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE
);
CREATE TABLE stations (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    name_sig TEXT,
    system_label TEXT,
    lat REAL,
    lon REAL
);
CREATE TABLE line_stops (
    id INTEGER PRIMARY KEY,
    line_id INTEGER NOT NULL,
    direction INTEGER NOT NULL,
    avenue_id INTEGER,
    station_id INTEGER NOT NULL,
    stop_sequence INTEGER NOT NULL,
    FOREIGN KEY (line_id) REFERENCES lines(id),
    FOREIGN KEY (avenue_id) REFERENCES avenues(id),
    FOREIGN KEY (station_id) REFERENCES stations(id)
);
CREATE INDEX idx_line_stops_lookup ON line_stops(line_id, direction, avenue_id, stop_sequence);
CREATE INDEX idx_stations_coords ON stations(lat, lon);
"""


def norm(value: str) -> str:
    value = unicodedata.normalize("NFKD", value).encode("ascii", "ignore").decode()
    value = re.sub(r"[^a-z0-9]+", " ", value.lower())
    return re.sub(r"\s+", " ", value).strip()


def load_variants():
    variants = {}
    for filename, offset in JSON_VARIANTS:
        with open(os.path.join(JSON_BASE, filename), encoding="utf-8") as handle:
            variants[filename] = {"data": json.load(handle), "offset": offset}
    return variants


def sequence(variants, filename, transport, line):
    raw = variants[filename]["data"].get(transport, {}).get(line)
    if raw is None:
        return None
    if isinstance(raw, list):
        return raw[variants[filename]["offset"] :]
    if isinstance(raw, dict):
        result = []
        for key, value in raw.items():
            if key == "_nombre_linea":
                continue
            result.extend(value)
        return result
    raise TypeError(f"Formato no soportado en {filename}/{transport}/{line}: {type(raw)}")


def message(variants, filename, transport, line):
    raw = variants[filename]["data"].get(transport, {}).get(line)
    if raw is None:
        return None
    if isinstance(raw, list):
        return raw[0] if variants[filename]["offset"] == 1 and raw else None
    if isinstance(raw, dict):
        return raw.get("_nombre_linea")
    raise TypeError(f"Formato no soportado en {filename}/{transport}/{line}: {type(raw)}")


def build_canonical_lines(variants):
    main = variants[JSON_MAIN]["data"]
    canonical = []
    for transport, lines in main.items():
        keys = list(lines)
        used = set()
        for index, key in enumerate(keys):
            if key in used:
                continue
            match = re.match(r"^(.*?)\s*\((.*)\)$", key)
            pair = None
            if match and transport == "Trolebús":
                base = match.group(1)
                for candidate in keys[index + 1 :]:
                    if candidate in used:
                        continue
                    candidate_match = re.match(r"^(.*?)\s*\((.*)\)$", candidate)
                    if candidate_match and candidate_match.group(1) == base:
                        pair = candidate
                        break
            if pair:
                dir_0 = re.match(r"^.*?\s*\((.*)\)$", key).group(1)
                dir_1 = re.match(r"^.*?\s*\((.*)\)$", pair).group(1)
                canonical.append(
                    {
                        "transport": transport,
                        "name": match.group(1),
                        "message_name": message(variants, JSON_MAIN, transport, key) or "",
                        "is_symmetric": 0,
                        "dir_0": dir_0,
                        "dir_1": dir_1,
                        "seq_0": sequence(variants, JSON_MAIN, transport, key),
                        "seq_1": sequence(variants, JSON_MAIN, transport, pair),
                        "key_0": key,
                        "key_1": pair,
                    }
                )
                used.add(key)
                used.add(pair)
                continue

            seq = sequence(variants, JSON_MAIN, transport, key)
            msg = message(variants, JSON_MAIN, transport, key) or ""
            if transport == "Trolebús" and match:
                inner = match.group(2)
                if " a " in inner:
                    start, end = inner.split(" a ", 1)
                    dir_0, dir_1 = f"{start} a {end}", f"{end} a {start}"
                elif " - " in inner:
                    start, end = inner.split(" - ", 1)
                    dir_0, dir_1 = f"{start} - {end}", f"{end} - {start}"
                else:
                    dir_0 = dir_1 = inner
            elif transport == "Pumabús" and match:
                dir_0 = dir_1 = match.group(2)
            else:
                dir_0 = f"{seq[0]} a {seq[-1]}"
                if seq[0] == seq[-1]:
                    dir_0 = dir_1 = match.group(2) if match else seq[0]
                else:
                    dir_1 = f"{seq[-1]} a {seq[0]}"
            canonical.append(
                {
                    "transport": transport,
                    "name": key,
                    "message_name": msg,
                    "is_symmetric": 1,
                    "dir_0": dir_0,
                    "dir_1": dir_1,
                    "seq_0": seq,
                    "seq_1": None,
                    "key_0": key,
                    "key_1": None,
                }
            )
            used.add(key)
    return canonical


def geojson_path(filename: str) -> str:
    """Ubica un GeoJSON en JSON_BASE o en su subcarpeta 'ubications'.

    La carpeta de origen ha tenido ambas disposiciones (los .geojson junto a
    los .JSON o dentro de 'ubications'); se aceptan las dos.
    """
    for directory in (os.path.join(JSON_BASE, "ubications"), JSON_BASE):
        path = os.path.join(directory, filename)
        if os.path.exists(path):
            return path
    raise FileNotFoundError(
        f"No se encontró {filename} en {JSON_BASE} ni en {JSON_BASE}/ubications"
    )


def load_geo_coords():
    result = {}
    for transport, filename in GEOJSON.items():
        with open(geojson_path(filename), encoding="utf-8") as handle:
            data = json.load(handle)
        exact, normalized = {}, {}
        for feature in data["features"]:
            name = feature["properties"]["NOMBRE"]
            lon, lat = feature["geometry"]["coordinates"][:2]
            exact[name] = (lat, lon)
            normalized.setdefault(norm(name), (lat, lon))
        result[transport] = (exact, normalized)
    return result


def fallback_coord(geo, transport, name):
    exact, normalized = geo.get(transport, ({}, {}))
    if name in exact:
        return exact[name]
    if norm(name) in normalized:
        return normalized[norm(name)]
    base = name.split("/")[0]
    if base in exact:
        return exact[base]
    if norm(base) in normalized:
        return normalized[norm(base)]
    return (None, None)


def load_station_overrides():
    """Coordenadas de `tool/coordenadas_overrides.json` -> {(transporte, parada): (lat, lon)}."""
    if not os.path.exists(OVERRIDES_PATH):
        return {}
    with open(OVERRIDES_PATH, encoding="utf-8") as handle:
        data = json.load(handle)
    result = {}
    for transport, stations in data.items():
        for name, coords in stations.items():
            lat, lon = coords[0], coords[1]
            result[(transport, name)] = (lat, lon)
    return result


def variant_name_sig(variants, transport, key, index):
    for filename in ("movilidadIntegrada_SIG.JSON", "movilidadIntegrada_Ambos.JSON"):
        seq = sequence(variants, filename, transport, key)
        if seq is not None and index < len(seq):
            return seq[index]
    return None


def old_line_key(name: str, transport: str):
    """Normaliza nombres para emparejar contra la BD anterior."""
    if transport == "Trolebús":
        match = re.match(r"^(.*?)\s*\(", name)
        return match.group(1) if match else name
    return name


def parse_args():
    parser = argparse.ArgumentParser(
        description="Genera la base SQLite de movilidad integrada."
    )
    parser.add_argument(
        "output",
        nargs="?",
        default=TARGET,
        help="Ruta de la base a generar (por defecto: assets/data/db/movilidadIntegrada.db).",
    )
    parser.add_argument(
        "--old-db",
        default=None,
        help="Base anterior de la que conservar RTP/Corredores y coordenadas.",
    )
    return parser.parse_args()


def main():
    args = parse_args()
    output = args.output
    old_path = args.old_db or output
    variants = load_variants()
    canonical = build_canonical_lines(variants)
    geo = load_geo_coords()
    station_overrides = load_station_overrides()
    if station_overrides:
        print(f"Overrides de coordenadas: {len(station_overrides)} paradas")

    old = None
    old_lines_by_message = {}
    old_stops = {}
    coord_overrides = {}
    if os.path.exists(old_path):
        old = sqlite3.connect(old_path)
        old.row_factory = sqlite3.Row
    else:
        print(
            f"Aviso: no existe {old_path}; se generará solo con los JSON/GeoJSON "
            "(sin RTP ni Corredores Concesionados)."
        )
    if old is not None:
        for row in old.execute(
            "SELECT t.name AS transport, l.* FROM lines l JOIN transports t ON t.id = l.transport_id"
        ):
            old_lines_by_message.setdefault((row["transport"], row["message_name"]), []).append(row)
        for row in old.execute(
            """
            SELECT t.name AS transport, l.id AS line_id, ls.direction, ls.stop_sequence,
                   s.id AS station_id, s.name, s.name_sig, s.lat, s.lon
            FROM line_stops ls
            JOIN lines l ON l.id = ls.line_id
            JOIN transports t ON t.id = l.transport_id
            JOIN stations s ON s.id = ls.station_id
            WHERE l.transport_id <= 9
            """
        ):
            old_stops[(row["transport"], row["line_id"], row["direction"], row["stop_sequence"])] = row
        for row in old.execute("SELECT system_label, name, lat, lon FROM stations WHERE lat IS NOT NULL AND lon IS NOT NULL"):
            coord_overrides.setdefault((row["system_label"], row["name"]), (row["lat"], row["lon"]))

    temporary = output + ".tmp"
    if os.path.exists(temporary):
        os.remove(temporary)
    con = sqlite3.connect(temporary)
    con.executescript(SCHEMA)
    cursor = con.cursor()

    transport_ids = {}
    for transport_id, name in enumerate(variants[JSON_MAIN]["data"], start=1):
        cursor.execute(
            "INSERT INTO transports(id, name, category_code, has_avenues) VALUES (?, ?, ?, ?)",
            (transport_id, name, CATEGORIES[name], 0),
        )
        transport_ids[name] = transport_id

    station_ids = {}
    next_station_id = 1

    def get_station(transport, name, name_sig, lat, lon):
        nonlocal next_station_id
        key = (transport, name, name_sig, lat, lon)
        if key not in station_ids:
            cursor.execute(
                "INSERT INTO stations(id, name, name_sig, system_label, lat, lon) VALUES (?, ?, ?, ?, ?, ?)",
                (next_station_id, name, name_sig, transport, lat, lon),
            )
            station_ids[key] = next_station_id
            next_station_id += 1
        return station_ids[key]

    line_id = 1
    for line in canonical:
        old_line = None
        candidates = old_lines_by_message.get((line["transport"], line["message_name"]), [])
        if candidates:
            wanted = old_line_key(line["name"], line["transport"])
            for candidate in candidates:
                if old_line_key(candidate["name"], line["transport"]) == wanted:
                    old_line = candidate
                    break
            if old_line is None:
                old_line = candidates[0]

        # Para una sola dirección, usa la identidad/coordenada de la parada antigua
        # cuando la secuencia coincide; si cambió, recoloca por nombre.
        old_for_direction = {}
        if old_line is not None:
            rows = [
                row
                for (transport, lid, direction, _), row in old_stops.items()
                if transport == line["transport"] and lid == old_line["id"] and direction == 0
            ]
            rows.sort(key=lambda row: row["stop_sequence"])
            old_for_direction[0] = rows
        if not line["is_symmetric"] and old_line is not None:
            rows = [
                row
                for (transport, lid, direction, _), row in old_stops.items()
                if transport == line["transport"] and lid == old_line["id"] and direction == 1
            ]
            rows.sort(key=lambda row: row["stop_sequence"])
            old_for_direction[1] = rows

        cursor.execute(
            "INSERT INTO lines(id, transport_id, name, message_name, is_symmetric, dir_0_label, dir_1_label)"
            " VALUES (?, ?, ?, ?, ?, ?, ?)",
            (
                line_id,
                transport_ids[line["transport"]],
                line["name"],
                line["message_name"],
                line["is_symmetric"],
                line["dir_0"],
                line["dir_1"],
            ),
        )

        for direction, key, seq in ((0, line["key_0"], line["seq_0"]), (1, line["key_1"], line["seq_1"])):
            if key is None or seq is None:
                continue
            old_rows = old_for_direction.get(direction, [])
            by_name = {}
            for row in old_rows:
                by_name.setdefault(row["name"], []).append(row)
            used_old = set()

            for index, name in enumerate(seq):
                old_row = None
                if old_rows and len(old_rows) == len(seq):
                    old_row = old_rows[index]
                    shift = 0
                    while shift < len(old_rows) and old_row["name"] != name and index + shift < len(old_rows):
                        shifted = old_rows[index + shift]
                        if shifted["name"] == name:
                            old_row = shifted
                            break
                        shift += 1
                if old_row is None or old_row["name"] != name:
                    for candidate in by_name.get(name, []):
                        if candidate["stop_sequence"] not in used_old:
                            old_row = candidate
                            break
                        old_row = candidate
                override = station_overrides.get((line["transport"], name))
                if override is not None:
                    # Coordenadas resueltas y validadas: mandan sobre la BD anterior.
                    lat, lon = override
                    name_sig = variant_name_sig(variants, line["transport"], key, index)
                    if name_sig == name:
                        name_sig = None
                elif old_row is not None and old_row["name"] == name:
                    used_old.add(old_row["stop_sequence"])
                    lat, lon = old_row["lat"], old_row["lon"]
                    name_sig = old_row["name_sig"]
                else:
                    lat, lon = coord_overrides.get(
                        (line["transport"], name), fallback_coord(geo, line["transport"], name)
                    )
                    name_sig = variant_name_sig(variants, line["transport"], key, index)
                    if name_sig == name:
                        name_sig = None
                station_id = get_station(line["transport"], name, name_sig, lat, lon)
                cursor.execute(
                    "INSERT INTO line_stops(line_id, direction, avenue_id, station_id, stop_sequence)"
                    " VALUES (?, ?, NULL, ?, ?)",
                    (line_id, direction, station_id, index + 1),
                )
        line_id += 1

    external_data = None
    if old is not None:
        external_data = {
            "transports": old.execute(
                "SELECT * FROM transports WHERE id > 9 ORDER BY id"
            ).fetchall(),
            "lines": old.execute("SELECT * FROM lines WHERE transport_id > 9 ORDER BY id").fetchall(),
            "avenues": old.execute("SELECT * FROM avenues ORDER BY id").fetchall(),
            "stations": old.execute(
                "SELECT * FROM stations WHERE system_label IN ('RTP', 'Corredores Concesionados') ORDER BY id"
            ).fetchall(),
            "stops": old.execute(
                """
                SELECT ls.* FROM line_stops ls
                JOIN lines l ON l.id = ls.line_id
                WHERE l.transport_id > 9
                ORDER BY ls.id
                """
            ).fetchall(),
        }

    if external_data:
        old_to_new_line = {}
        old_to_new_station = {}
        for row in external_data["transports"]:
            cursor.execute(
                "INSERT INTO transports(id, name, category_code, has_avenues) VALUES (?, ?, ?, ?)",
                (row["id"], row["name"], row["category_code"], row["has_avenues"]),
            )
        for row in external_data["lines"]:
            cursor.execute(
                "INSERT INTO lines(id, transport_id, name, message_name, is_symmetric, dir_0_label, dir_1_label)"
                " VALUES (?, ?, ?, ?, ?, ?, ?)",
                (
                    line_id,
                    row["transport_id"],
                    row["name"],
                    row["message_name"],
                    row["is_symmetric"],
                    row["dir_0_label"],
                    row["dir_1_label"],
                ),
            )
            old_to_new_line[row["id"]] = line_id
            line_id += 1
        for row in external_data["avenues"]:
            cursor.execute("INSERT INTO avenues(id, name) VALUES (?, ?)", (row["id"], row["name"]))
        for row in external_data["stations"]:
            cursor.execute(
                "INSERT INTO stations(id, name, name_sig, system_label, lat, lon) VALUES (?, ?, ?, ?, ?, ?)",
                (next_station_id, row["name"], row["name_sig"], row["system_label"], row["lat"], row["lon"]),
            )
            old_to_new_station[row["id"]] = next_station_id
            next_station_id += 1
        for row in external_data["stops"]:
            cursor.execute(
                "INSERT INTO line_stops(line_id, direction, avenue_id, station_id, stop_sequence)"
                " VALUES (?, ?, ?, ?, ?)",
                (
                    old_to_new_line[row["line_id"]],
                    row["direction"],
                    row["avenue_id"],
                    old_to_new_station[row["station_id"]],
                    row["stop_sequence"],
                ),
            )

    con.commit()
    con.close()
    if old is not None:
        old.close()
    os.replace(temporary, output)
    print(f"Base de datos construida: {output}")
    print(f"Líneas JSON/GeoJSON: {len(canonical)}")


if __name__ == "__main__":
    main()
