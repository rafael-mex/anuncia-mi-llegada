#!/usr/bin/env python3
"""Aplica tool/coordenadas_overrides.json a la base SQLite de movilidad.

Actualiza `stations.lat/lon` para cada par (transporte, parada) del archivo de
overrides. Es idempotente y se ejecuta al final del pipeline, después de
`build_movilidad_db.py`, `agregar_linea_0_trolebus.sql` y
`ordenar_y_renombrar_lineas.py` (así cubre también las paradas que no vienen de
los JSON, como la Línea 0 del Trolebús).

Uso:
    python3 tool/aplicar_overrides_coordenadas.py [--db ruta.db] [--overrides ruta.json]
"""

from __future__ import annotations

import argparse
import json
import os
import sqlite3

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_DB = os.path.join(ROOT, "assets", "data", "db", "movilidadIntegrada.db")
DEFAULT_OVERRIDES = os.environ.get("MOVILIDAD_OVERRIDES") or os.path.join(
    ROOT, "tool", "coordenadas_overrides.json"
)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default=DEFAULT_DB)
    parser.add_argument("--overrides", default=DEFAULT_OVERRIDES)
    args = parser.parse_args()

    if not os.path.exists(args.overrides):
        print(f"No existe el archivo de overrides: {args.overrides}")
        return 0
    with open(args.overrides, encoding="utf-8") as handle:
        overrides = json.load(handle)

    conn = sqlite3.connect(args.db)
    applied = 0
    missing: list[tuple[str, str]] = []
    with conn:
        for transport, stations in overrides.items():
            for name, coords in stations.items():
                lat, lon = coords[0], coords[1]
                cur = conn.execute(
                    "UPDATE stations SET lat = ?, lon = ? "
                    "WHERE system_label = ? AND name = ?",
                    (lat, lon, transport, name),
                )
                if cur.rowcount:
                    applied += cur.rowcount
                else:
                    missing.append((transport, name))

    print(f"Aplicados: {applied} actualizaciones")
    if missing:
        print(f"Sin coincidencia en la base ({len(missing)}):")
        for transport, name in missing:
            print(f"   - {transport}: {name}")

    remaining = conn.execute(
        """
        SELECT COUNT(*) FROM (
            SELECT DISTINCT s.id FROM stations s
            JOIN line_stops ls ON ls.station_id = s.id
            WHERE s.lat IS NULL OR s.lon IS NULL
        )
        """
    ).fetchone()[0]
    print(f"Estaciones usadas que siguen sin coordenadas: {remaining}")
    conn.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
