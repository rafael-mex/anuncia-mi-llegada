#!/usr/bin/env python3
"""Ordena y renombra las líneas de la base de movilidad integrada.

Modificaciones que aplica directamente sobre el archivo .db:

1. RTP (transport_id=10) y Corredores Concesionados (11): reordena las líneas
   con orden natural:
     * se ordena de forma numérica; a igual número, alfabética;
     * si la ruta empieza con letras y luego números, primero alfabética y a
       igual letra, numérica.
2. Trolebús (transport_id=3): deja la "Línea 0" antes de la "Línea 1".
3. Restaura el texto entre paréntesis de cada línea a partir de
   movilidadIntegrada.JSON (fuera del proyecto). Como el JSON tiene las líneas
   duplicadas (una por dirección), se elige la clave cuyo paréntesis coincide
   exactamente con la columna `dir_0_label`.
4. Cablebús: fija el destino "A a B" en el nombre a partir de la columna
   `dir_0_label` ("Línea 1" -> "Línea 1 (Indios Verdes a Cuautepec)"). Esta
   regla gana sobre el JSON, así que funciona aunque el JSON solo traiga el
   nombre base o un paréntesis de orientación ("Poniente a Oriente").

El orden de las líneas se refleja reasignando `lines.id` (la app ordena por
ese campo) y actualizando `line_stops.line_id` en la misma transacción.

Uso:
    python3 tool/ordenar_y_renombrar_lineas.py [--db ruta.db] [--json ruta.JSON]
                                               [--dry-run]
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sqlite3

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_DB = os.path.join(ROOT, "assets", "data", "db", "movilidadIntegrada.db")
DEFAULT_JSON = os.environ.get("MOVILIDAD_JSON_DIR") or os.path.join(
    os.path.dirname(ROOT), "json_y_geojson"
)
DEFAULT_JSON = os.path.join(DEFAULT_JSON, "movilidadIntegrada.JSON")

# Transportes cuyo orden se recalcula con orden natural.
NATURAL_SORT_TRANSPORTS = {"RTP", "Corredores Concesionados"}
# Transporte donde la "Línea 0" debe ir al inicio.
TROLEBUS = "Trolebús"
# Transporte cuyo destino "A a B" se fija desde la columna dir_0_label.
CABLEBUS = "Cablebús"

# Nombres que no provienen del JSON (p. ej. la Línea 0, que no está ahí) y que
# se fijan a mano: (transporte, nombre base) -> nombre completo.
MANUAL_NAMES = {
    ("Trolebús", "Línea 0"): "Línea 0 (Chapultepec a Ciudad Universitaria)",
}

_OFFSET = 1_000_000


def natural_key(name: str):
    """Clave de orden natural: números por valor, texto alfabético.

    Al comparar un fragmento numérico contra uno de texto, el numérico va
    primero (por eso el prefijo (0, ...) vs (1, ...)).
    """
    key = []
    for part in re.split(r"(\d+)", name):
        if not part:
            continue
        if part.isdigit():
            key.append((0, int(part)))
        else:
            key.append((1, part.casefold()))
    return key


def split_key(name: str):
    """Separa 'Base (paréntesis)' en ('Base', 'paréntesis')."""
    if " (" in name and name.endswith(")"):
        i = name.index(" (")
        return name[:i], name[i + 2 : -1]
    return name, None


def load_json_lookup(path: str):
    """(transporte, base, paréntesis) -> clave completa del JSON."""
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
    lookup = {}
    for transport, lines in data.items():
        for key in lines:
            base, paren = split_key(key)
            lookup[(transport, base, paren)] = key
    return lookup


def restore_names(conn, lookup):
    """Devuelve {line_id: nuevo_nombre} para las líneas a renombrar."""
    transports = {r[0]: r[1] for r in conn.execute("SELECT id, name FROM transports")}
    changes = {}
    for line_id, transport_id, name, dir_0 in conn.execute(
        "SELECT id, transport_id, name, dir_0_label FROM lines"
    ):
        transport = transports.get(transport_id)
        if transport not in lookup_transports(lookup):
            continue
        base, _ = split_key(name)
        key = lookup.get((transport, base, dir_0))
        if key is None:
            key = MANUAL_NAMES.get((transport, base))
        if key and key != name:
            changes[line_id] = key
    return changes


def lookup_transports(lookup):
    return {t for (t, _, _) in lookup}


def derived_names(conn):
    """Nombres derivados de columnas de la BD (con prioridad sobre el JSON).

    Cablebús: el nombre de cada línea debe terminar con el destino "A a B",
    que ya vive en la columna `dir_0_label`. Se toma el nombre base (sin el
    paréntesis anterior, si lo hubiera) y se le agrega el destino. Es
    idempotente: correrlo de nuevo produce el mismo nombre.
    """
    transports = {r[0]: r[1] for r in conn.execute("SELECT id, name FROM transports")}
    changes = {}
    for line_id, transport_id, name, dir_0 in conn.execute(
        "SELECT id, transport_id, name, dir_0_label FROM lines"
    ):
        if transports.get(transport_id) != CABLEBUS or not dir_0:
            continue
        base, _ = split_key(name)
        new_name = f"{base} ({dir_0})"
        if new_name != name:
            changes[line_id] = new_name
    return changes


def compute_order(conn):
    """Devuelve {line_id_viejo: line_id_nuevo}."""
    transports = {r[0]: r[1] for r in conn.execute("SELECT id, name FROM transports")}
    rows = list(
        conn.execute("SELECT id, transport_id, name FROM lines ORDER BY id")
    )
    by_transport = {}
    for line_id, transport_id, name in rows:
        by_transport.setdefault(transport_id, []).append((line_id, name))

    mapping = {}
    new_id = 1
    for transport_id in sorted(by_transport):
        lines = by_transport[transport_id]
        transport = transports[transport_id]
        if transport in NATURAL_SORT_TRANSPORTS:
            lines.sort(key=lambda item: natural_key(item[1]))
        elif transport == TROLEBUS:
            zero = [item for item in lines if item[1] == "Línea 0"]
            rest = [item for item in lines if item[1] != "Línea 0"]
            lines = zero + rest
        for line_id, _ in lines:
            mapping[line_id] = new_id
            new_id += 1
    return mapping


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default=DEFAULT_DB)
    parser.add_argument("--json", default=DEFAULT_JSON)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    lookup = load_json_lookup(args.json)
    conn = sqlite3.connect(args.db)

    name_changes = restore_names(conn, lookup)
    # Los nombres derivados (Cablebús) tienen prioridad sobre el lookup del JSON.
    name_changes.update(derived_names(conn))
    order = compute_order(conn)

    print(f"Base: {args.db}")
    print(f"Renombres: {len(name_changes)}")
    for line_id in sorted(name_changes):
        print(f"   {line_id:>3} -> {name_changes[line_id]!r}")

    if args.dry_run:
        transports = {r[0]: r[1] for r in conn.execute("SELECT id, name FROM transports")}
        old = {r[0]: (r[1], r[2]) for r in conn.execute("SELECT id, transport_id, name FROM lines")}
        for transport_id in sorted(transports):
            transport = transports[transport_id]
            if transport not in NATURAL_SORT_TRANSPORTS and transport != TROLEBUS:
                continue
            print(f"\n== Orden final {transport} ==")
            items = [
                (order[lid], nm)
                for lid, (tid, nm) in old.items()
                if tid == transport_id
            ]
            for new_id, name in sorted(items):
                print(f"   {new_id:>3}  {name}")
        conn.close()
        return

    with conn:
        conn.execute("PRAGMA foreign_keys=OFF")
        conn.execute(f"UPDATE lines SET id = id + {_OFFSET}")
        conn.execute(f"UPDATE line_stops SET line_id = line_id + {_OFFSET}")
        for old_id, new_name in name_changes.items():
            conn.execute("UPDATE lines SET name = ? WHERE id = ?", (new_name, old_id + _OFFSET))
        for old_id, new_id in order.items():
            conn.execute("UPDATE lines SET id = ? WHERE id = ?", (new_id, old_id + _OFFSET))
            conn.execute(
                "UPDATE line_stops SET line_id = ? WHERE line_id = ?",
                (new_id, old_id + _OFFSET),
            )

    print("\nVerificación:")
    print("   integrity_check:", conn.execute("PRAGMA integrity_check").fetchone()[0])
    print("   foreign_key_check:", conn.execute("PRAGMA foreign_key_check").fetchall() or "ok")
    print("   lines:", conn.execute("SELECT COUNT(*) FROM lines").fetchone()[0])
    print("   line_stops:", conn.execute("SELECT COUNT(*) FROM line_stops").fetchone()[0])
    conn.close()


if __name__ == "__main__":
    main()
