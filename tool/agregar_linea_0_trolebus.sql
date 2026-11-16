-- ============================================================
-- Agrega la Línea 0 del Trolebús (Chapultepec <-> Ciudad Universitaria)
-- Idempotente: se puede ejecutar varias veces sin duplicar datos.
--
-- Uso:
--   sqlite3 assets/data/db/movilidadIntegrada.db < tool/agregar_linea_0_trolebus.sql
-- ============================================================

BEGIN;

-- ------------------------------------------------------------
-- 1) Línea 0
-- ------------------------------------------------------------
INSERT INTO lines (transport_id, name, message_name, is_symmetric, dir_0_label, dir_1_label)
SELECT 3, 'Línea 0', 'línea 0 del trolebús', 0,
       'Chapultepec a Ciudad Universitaria',
       'Ciudad Universitaria a Chapultepec'
WHERE NOT EXISTS (
    SELECT 1 FROM lines WHERE transport_id = 3 AND name = 'Línea 0'
);

-- ------------------------------------------------------------
-- 2) Paradas en orden por dirección
--    Dirección 0: Chapultepec -> Ciudad Universitaria (31)
--    Dirección 1: Ciudad Universitaria -> Chapultepec (32)
-- ------------------------------------------------------------
CREATE TEMP TABLE l0_stops (
    direction     INTEGER NOT NULL,
    stop_sequence INTEGER NOT NULL,
    name          TEXT NOT NULL,
    PRIMARY KEY (direction, stop_sequence)
);

INSERT INTO l0_stops (direction, stop_sequence, name) VALUES
-- Dirección 0
(0,  1, 'Terminal Chapultepec'),
(0,  2, 'Metro Juanacatlán'),
(0,  3, 'Circuito Interior Y Benjamin Franklin'),
(0,  4, 'Progreso - Avenida Revolución'),
(0,  5, 'Revolución - José Martí'),
(0,  6, 'Héroes de Padierna'),
(0,  7, 'Avenida Revolución - 11 de Abril'),
(0,  8, 'Calle 2'),
(0,  9, 'San Pedro de Los Pinos'),
(0, 10, 'Calle 10'),
(0, 11, 'Metro San Antonio'),
(0, 12, 'Rembrandt'),
(0, 13, 'Murillo'),
(0, 14, 'Revolución Y Metro Mixcoac'),
(0, 15, 'Tiziano'),
(0, 16, 'Revolución - La Castañeda'),
(0, 17, 'Avenida Revolución - Miguel Cabrera'),
(0, 18, 'Eje Vial 4 Poniente - Merced Gómez'),
(0, 19, 'Avenida Revolución #434'),
(0, 20, 'Hospital Darío Fernández'),
(0, 21, 'Metro - Barranca del Muerto'),
(0, 22, 'Sofia'),
(0, 23, 'Avenida Revolución - Tlacopac'),
(0, 24, 'María Luisa'),
(0, 25, 'Avenida Revolución - Av. Altavista'),
(0, 26, 'Altavista Las Flores'),
(0, 27, 'Av. Revolución - Dr. Gálvez'),
(0, 28, 'Calle Río Cuauhtémoc - Rey Cuauhtémoc'),
(0, 29, 'Avenida Revolución #13934'),
(0, 30, 'Revolución Y Puente San Jerononimo'),
(0, 31, 'Ciudad Universitaria'),
-- Dirección 1
(1,  1, 'Ciudad Universitaria'),
(1,  2, 'Avenida Revolución - Avenida San Jeronimo'),
(1,  3, 'Avenida Río de La Magdalena #33774'),
(1,  4, 'Revolución Y Cuauhtémoc'),
(1,  5, 'Doctor Gálvez'),
(1,  6, 'Avenida Revolución - La Paz'),
(1,  7, 'Altavista Las Flores'),
(1,  8, 'Av. Revolución - Cracovia'),
(1,  9, 'Avenida Revolución - Fernando Villalpando'),
(1, 10, 'Avenida Revolución - Juventino Rosas'),
(1, 11, 'Metro Barranca del Muerto'),
(1, 12, 'Avenida Revolucion - Jose Maria Velazco'),
(1, 13, 'Diego Becerra'),
(1, 14, 'Avenida Revolucion - Los Juarez'),
(1, 15, 'Av. Patriotismo - Parque Goya'),
(1, 16, 'Calle de Empresa - Cto. Interior'),
(1, 17, 'Cto. Interior - Rubens'),
(1, 18, 'Circuito Interior Y Holbein'),
(1, 19, 'Tintoreto'),
(1, 20, 'Calle 21'),
(1, 21, 'Avenida Patriotismo 435'),
(1, 22, 'Circuito Interior Y Calle 9'),
(1, 23, 'Circuito Interior Y Puente La Morena'),
(1, 24, '11 de Abril'),
(1, 25, 'Circuito Interior Y 13 de Septiembre'),
(1, 26, 'José Martí'),
(1, 27, 'Circuito Interior - Av. Benjamín Franklin'),
(1, 28, 'Circuito Interior Y Tamaulipas'),
(1, 29, 'Diagonal Patriotismo'),
(1, 30, 'Francisco Márquez'),
(1, 31, 'Calle Matehuala #1041'),
(1, 32, 'Terminal Chapultepec');

-- ------------------------------------------------------------
-- 3) Estaciones faltantes de Trolebús
--    (Ciudad Universitaria ya existe y se reutiliza)
-- ------------------------------------------------------------
CREATE TEMP TABLE l0_names (name TEXT PRIMARY KEY);

INSERT INTO l0_names (name)
SELECT DISTINCT name FROM l0_stops;

INSERT INTO stations (name, name_sig, system_label, lat, lon)
SELECT n.name, NULL, 'Trolebús', NULL, NULL
FROM l0_names n
WHERE NOT EXISTS (
    SELECT 1 FROM stations s
    WHERE s.system_label = 'Trolebús' AND s.name = n.name
);

-- ------------------------------------------------------------
-- 4) Paradas de la línea (solo si aún no tiene ninguna)
-- ------------------------------------------------------------
CREATE TEMP TABLE l0_station_ids AS
SELECT name, MIN(id) AS station_id
FROM stations
WHERE system_label = 'Trolebús'
GROUP BY name;

CREATE TEMP TABLE l0_should_insert AS
SELECT CASE WHEN COUNT(*) = 0 THEN 1 ELSE 0 END AS ok
FROM line_stops
WHERE line_id = (SELECT id FROM lines WHERE transport_id = 3 AND name = 'Línea 0');

INSERT INTO line_stops (line_id, direction, avenue_id, station_id, stop_sequence)
SELECT l.id, t.direction, NULL, m.station_id, t.stop_sequence
FROM l0_stops t
JOIN l0_station_ids m ON m.name = t.name
JOIN lines l ON l.transport_id = 3 AND l.name = 'Línea 0'
CROSS JOIN l0_should_insert g
WHERE g.ok = 1
ORDER BY t.direction, t.stop_sequence;

COMMIT;

-- ------------------------------------------------------------
-- 5) Verificación
-- ------------------------------------------------------------
SELECT 'Línea 0' AS dato,
       l.id AS line_id,
       (SELECT COUNT(*) FROM line_stops WHERE line_id = l.id AND direction = 0) AS paradas_dir_0,
       (SELECT COUNT(*) FROM line_stops WHERE line_id = l.id AND direction = 1) AS paradas_dir_1
FROM lines l
WHERE l.transport_id = 3 AND l.name = 'Línea 0';
