-- Verificación de la base de datos de movilidad integrada.
-- Uso:
--   sqlite3 -readonly assets/data/db/movilidadIntegrada.db < tool/verificar_movilidad_db.sql

.headers on
.mode column

.print ''
.print '=== Conteo de tablas ==='
.width 14 8
SELECT 'transports' AS tabla, COUNT(*) AS filas FROM transports
UNION ALL SELECT 'lines', COUNT(*) FROM lines
UNION ALL SELECT 'avenues', COUNT(*) FROM avenues
UNION ALL SELECT 'stations', COUNT(*) FROM stations
UNION ALL SELECT 'line_stops', COUNT(*) FROM line_stops
ORDER BY tabla;

.print ''
.print '=== Integridad ==='
.width 18 20
SELECT 'integrity_check' AS verificacion, * FROM pragma_integrity_check;
SELECT 'foreign_key_check' AS verificacion, COUNT(*) AS errores FROM pragma_foreign_key_check();

.print ''
.print '=== Resumen por transporte ==='
.width 30 8 9
SELECT t.name AS transporte,
       COUNT(DISTINCT l.id) AS lineas,
       COUNT(ls.id) AS paradas
FROM transports t
LEFT JOIN lines l ON l.transport_id = t.id
LEFT JOIN line_stops ls ON ls.line_id = l.id
GROUP BY t.id
ORDER BY t.id;

.print ''
.print '=== Cambios recientes esperados ==='
.width 58 58
SELECT name AS linea, dir_0_label AS direccion
FROM lines
WHERE name LIKE 'Ruta 8 (%';

.width 14 32
SELECT ls.stop_sequence AS secuencia, s.name AS parada
FROM line_stops ls
JOIN stations s ON s.id = ls.station_id
JOIN lines l ON l.id = ls.line_id
WHERE l.name = 'Línea 10 (Santa Marta a Constitución de 1917)'
  AND ls.direction = 0
ORDER BY ls.stop_sequence
LIMIT 3;

.width 30 52
SELECT t.name AS transporte, l.message_name AS mensaje
FROM lines l
JOIN transports t ON t.id = l.transport_id
WHERE l.name = 'Línea 2 (Servicio Eléctrico)';

.print ''
.print '=== Cablebús: destino "A a B" en el nombre ==='
.width 62 40
SELECT l.name AS linea, l.dir_0_label AS destino
FROM lines l
JOIN transports t ON t.id = l.transport_id
WHERE t.name = 'Cablebús'
ORDER BY l.id;

.print ''
.print '=== Nombres con paréntesis por transporte ==='
.width 30 16 8
SELECT t.name AS transporte,
       SUM(CASE WHEN l.name LIKE '% (%)' THEN 1 ELSE 0 END) AS con_parentesis,
       COUNT(*) AS total
FROM transports t
JOIN lines l ON l.transport_id = t.id
GROUP BY t.id
ORDER BY t.id;
