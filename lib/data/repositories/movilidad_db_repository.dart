import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../models/mi_model.dart';
import '../models/station_point.dart';

/// Fuente de datos única de movilidad integrada (SQLite).
///
/// Sustituye a los archivos JSON y GeoJSON: entrega el mismo catálogo de
/// transportes/líneas/estaciones que consumía [MiRepository] y la lista de
/// estaciones con coordenadas que usaba la detección de estación cercana.
///
/// La base se empaqueta como asset y se copia una sola vez al almacenamiento
/// interno de la app para poder abrirla con `sqlite3`.
class MovilidadDbRepository {
  MovilidadDbRepository._();

  static final MovilidadDbRepository instance = MovilidadDbRepository._();

  static const String _dbAsset = 'assets/data/db/movilidadIntegrada.db';
  static const String _dbFileName = 'movilidadIntegrada.db';

  /// Sistemas considerados al detectar la estación más cercana.
  ///
  /// Se excluyen deliberadamente `RTP` y `Corredores Concesionados`: sus
  /// paradas no son estaciones con nombre propio que valga la pena anunciar.
  static const List<String> _nearbySystems = <String>[
    'Metro',
    'Metrobús',
    'Trolebús',
    'Cablebús',
    'Tren Ligero',
    'Mexibús',
    'Mexicable',
    'Trenes del Valle de México',
    'Pumabús',
  ];

  Database? _db;
  final Map<String, List<TransportsModel>> _transportsCache = {};
  List<StationPoint>? _stationsCache;

  /// Directorio donde se copia la base. Se puede sobrescribir en pruebas.
  @visibleForTesting
  Future<Directory> Function()? directoryProvider;

  Future<Directory> _targetDirectory() {
    final provider = directoryProvider;
    return provider != null ? provider() : getApplicationSupportDirectory();
  }

  Future<Database> _database() async {
    final existing = _db;
    if (existing != null) return existing;

    final directory = await _targetDirectory();
    final file = File('${directory.path}/$_dbFileName');

    final assetData = await rootBundle.load(_dbAsset);
    final bytes = assetData.buffer.asUint8List(
      assetData.offsetInBytes,
      assetData.lengthInBytes,
    );

    // Copia el asset cuando falta o cuando su contenido cambió. No basta con
    // comparar el tamaño: una edición de SQLite (por ejemplo renombrar líneas)
    // puede cambiar los datos sin cambiar el tamaño del archivo, y entonces la
    // copia anterior quedaría obsoleta y no se verían los cambios.
    final needsCopy = !file.existsSync()
        ? true
        : !listEquals(await file.readAsBytes(), bytes);
    if (needsCopy) {
      await file.writeAsBytes(bytes, flush: true);
    }

    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    _db = db;
    return db;
  }

  /// Catálogo de transportes con sus líneas, avenidas y estaciones.
  ///
  /// [showLineNamesInMessage] controla si cada línea expone el nombre que se
  /// usa en el mensaje; [showInstitutionsName] decide si las estaciones
  /// incluyen el nombre de la institución. Ambos vienen de las preferencias
  /// del usuario, igual que con los antiguos JSON.
  Future<List<TransportsModel>> loadTransports({
    required bool showLineNamesInMessage,
    required bool showInstitutionsName,
  }) async {
    final cacheKey =
        '${showLineNamesInMessage ? 1 : 0}${showInstitutionsName ? 1 : 0}';
    final cached = _transportsCache[cacheKey];
    if (cached != null) return cached;

    final db = await _database();
    // Dirección 0 por ahora; la dirección 1 se usará con el futuro botón de
    // reversa. Las líneas con ida y regreso distintos se exponen una sola vez.
    final rows = db.select('''
      SELECT t.id   AS transport_id,
            t.name AS transport_name,
            l.id   AS line_id,
            l.name AS line_name,
            l.message_name,
            ls.avenue_id,
            a.name AS avenue_name,
            s.name AS station_name,
            s.name_sig AS station_sig
      FROM line_stops ls
      JOIN lines l ON l.id = ls.line_id
      JOIN transports t ON t.id = l.transport_id
      JOIN stations s ON s.id = ls.station_id
      LEFT JOIN avenues a ON a.id = ls.avenue_id
      WHERE ls.direction = 0
      ORDER BY l.id, ls.stop_sequence
    ''');

    final transportNames = <int, String>{};
    final linesByTransport = <int, Map<int, _LineAcc>>{};

    for (final row in rows) {
      final transportId = row['transport_id'] as int;
      final lineId = row['line_id'] as int;

      transportNames[transportId] = row['transport_name'] as String;

      final lines = linesByTransport.putIfAbsent(
        transportId,
        () => <int, _LineAcc>{},
      );
      final line = lines.putIfAbsent(
        lineId,
        () => _LineAcc(
          id: lineId,
          name: row['line_name'] as String,
          messageName: row['message_name'] as String,
        ),
      );

      final stationName = _displayStation(row, showInstitutionsName);
      final avenueName = row['avenue_name'] as String?;

      if (avenueName == null) {
        line.stations.add(stationName);
      } else {
        line.hasAvenues = true;
        final avenue = line.avenueByName.putIfAbsent(avenueName, () {
          final created = _AvenueAcc(avenueName);
          line.avenues.add(created);
          return created;
        });
        avenue.stations.add(stationName);
      }
    }

    final sortedTransportIds = transportNames.keys.toList()
      ..sort((a, b) => transportNames[a]!.compareTo(transportNames[b]!));

    final result = <TransportsModel>[
      for (final transportId in sortedTransportIds)
        TransportsModel(
          name: transportNames[transportId]!,
          lines: [
            for (final line in linesByTransport[transportId]!.values)
              LinesModel(
                id: line.id,
                name: line.name,
                lineNameInMessage: showLineNamesInMessage
                    ? line.messageName
                    : '',
                stations: line.hasAvenues ? const [] : line.stations,
                avenues: [
                  for (final avenue in line.avenues)
                    AvenuesModel(name: avenue.name, stations: avenue.stations),
                ],
              ),
          ],
        ),
    ];

    _transportsCache[cacheKey] = result;
    return result;
  }

  /// Estaciones con coordenadas conocidas de los sistemas soportados.
  Future<List<StationPoint>> loadAllStations() async {
    final cached = _stationsCache;
    if (cached != null) return cached;

    final db = await _database();
    final placeholders = List.filled(_nearbySystems.length, '?').join(',');
    final rows = db.select(
      'SELECT name, name_sig, system_label, lat, lon FROM stations '
      'WHERE lat IS NOT NULL AND lon IS NOT NULL '
      'AND system_label IN ($placeholders)',
      _nearbySystems,
    );

    final stations = <StationPoint>[
      for (final row in rows)
        StationPoint(
          name: row['name'] as String,
          nameSig: row['name_sig'] as String?,
          system: (row['system_label'] as String?) ?? '',
          latitude: (row['lat'] as num).toDouble(),
          longitude: (row['lon'] as num).toDouble(),
        ),
    ];

    _stationsCache = stations;
    return stations;
  }

  @visibleForTesting
  void resetForTesting() {
    _db?.close();
    _db = null;
    _transportsCache.clear();
    _stationsCache = null;
  }

  /// Estaciones/avenidas de [line] en la [direction] indicada.
  ///
  /// Si la línea no tiene esa dirección guardada (líneas simétricas,
  /// is_symmetric = 1), devuelve la ida invertida.
  Future<LinesModel> loadLineDirection({
    required LinesModel line,
    required int direction,
    required bool showInstitutionsName,
  }) async {
    final db = await _database();
    final rows = db.select(
      '''
    SELECT ls.avenue_id,
           a.name AS avenue_name,
           s.name AS station_name,
           s.name_sig AS station_sig
    FROM line_stops ls
    JOIN stations s ON s.id = ls.station_id
    LEFT JOIN avenues a ON a.id = ls.avenue_id
    WHERE ls.line_id = ? AND ls.direction = ?
    ORDER BY ls.stop_sequence
  ''',
      [line.id, direction],
    );

    if (rows.isEmpty) {
      // Línea con una sola dirección: la vuelta es el reverso de la ida.
      return LinesModel(
        id: line.id,
        name: line.name,
        lineNameInMessage: line.lineNameInMessage,
        stations: line.stations.reversed.toList(),
        avenues: line.avenues.reversed
            .map(
              (a) => AvenuesModel(
                name: a.name,
                stations: a.stations.reversed.toList(),
              ),
            )
            .toList(),
      );
    }

    final stations = <String>[];
    final avenues = <AvenuesModel>[];
    final avenueByName = <String, AvenuesModel>{};

    for (final row in rows) {
      final stationName = _displayStation(row, showInstitutionsName);
      final avenueName = row['avenue_name'] as String?;
      if (avenueName == null) {
        stations.add(stationName);
      } else {
        final avenue = avenueByName.putIfAbsent(avenueName, () {
          final created = AvenuesModel(name: avenueName, stations: []);
          avenues.add(created);
          return created;
        });
        avenue.stations.add(stationName); // la lista es mutable
      }
    }

    final hasAvenues = avenues.isNotEmpty;
    return LinesModel(
      id: line.id,
      name: line.name,
      lineNameInMessage: line.lineNameInMessage,
      stations: hasAvenues ? const [] : stations,
      avenues: avenues,
    );
  }

  String _displayStation(Row row, bool showInstitutionsName) {
    final name = row['station_name'] as String;
    if (showInstitutionsName) return name;
    final nameSig = row['station_sig'] as String?;
    return (nameSig != null && nameSig.isNotEmpty) ? nameSig : name;
  }
}

class _LineAcc {
  _LineAcc({required this.name, required this.messageName, required this.id});

  final int id;
  final String name;
  final String messageName;
  final List<String> stations = <String>[];
  final List<_AvenueAcc> avenues = <_AvenueAcc>[];
  final Map<String, _AvenueAcc> avenueByName = <String, _AvenueAcc>{};
  bool hasAvenues = false;
}

class _AvenueAcc {
  _AvenueAcc(this.name);

  final String name;
  final List<String> stations = <String>[];
}
