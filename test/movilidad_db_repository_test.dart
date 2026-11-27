import 'dart:io';
import 'dart:typed_data';

import 'package:anuncia_mi_llegada/data/models/mi_model.dart';
import 'package:anuncia_mi_llegada/data/models/nearby_station_transport.dart';
import 'package:anuncia_mi_llegada/data/repositories/movilidad_db_repository.dart';
import 'package:anuncia_mi_llegada/data/repositories/stations_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('movilidad_db_test');
    MovilidadDbRepository.instance
      ..resetForTesting()
      ..directoryProvider = () async => tempDir;
  });

  tearDown(() {
    MovilidadDbRepository.instance.resetForTesting();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<List<TransportsModel>> load({
    bool lineNames = true,
    bool institutions = true,
  }) {
    return MovilidadDbRepository.instance.loadTransports(
      showLineNamesInMessage: lineNames,
      showInstitutionsName: institutions,
    );
  }

  test('incluye los 11 transportes, entre ellos RTP y Corredores', () async {
    final transports = await load();
    final names = transports.map((t) => t.name).toList();

    expect(transports.length, 11);
    expect(names, contains('RTP'));
    expect(names, contains('Corredores Concesionados'));
    expect(names, contains('Trolebús'));
  });

  test('Trolebús Línea 1 aparece una sola vez con la dirección 0', () async {
    final transports = await load();
    final trolebus = transports.firstWhere((t) => t.name == 'Trolebús');
    final linea1 = trolebus.lines
        .where((l) => l.name == 'Línea 1 (Central del Norte a Central del Sur)')
        .toList();

    expect(linea1.length, 1);
    expect(linea1.single.stations.length, 52);
    expect(linea1.single.lineNameInMessage, 'línea 1 del trolebús');
  });

  test('Trolebús coloca la Línea 0 antes de la Línea 1', () async {
    final transports = await load();
    final trolebus = transports.firstWhere((t) => t.name == 'Trolebús');

    expect(
      trolebus.lines.first.name,
      'Línea 0 (Chapultepec a Ciudad Universitaria)',
    );
    expect(trolebus.lines[1].name, startsWith('Línea 1 '));
  });

  test('el nombre de línea en el mensaje respeta la preferencia', () async {
    final transports = await load(lineNames: false);
    final trolebus = transports.firstWhere((t) => t.name == 'Trolebús');
    final linea1 = trolebus.lines.firstWhere(
      (l) => l.name.startsWith('Línea 1 '),
    );

    expect(linea1.lineNameInMessage, isEmpty);
  });

  test('RTP y Corredores quedan en orden natural', () async {
    final transports = await load();

    final rtp = transports.firstWhere((t) => t.name == 'RTP');
    expect(rtp.lines.first.name, startsWith('Ordinario1 L1'));
    expect(rtp.lines[4].name, startsWith('Ruta 1-D'));
    expect(rtp.lines.last.name, startsWith('Ruta 300-B'));

    final corredores = transports.firstWhere(
      (t) => t.name == 'Corredores Concesionados',
    );
    expect(corredores.lines.first.name, startsWith('Ruta 1A'));
    expect(corredores.lines.last.name, startsWith('Ruta Z4K'));
  });

  test(
    'las instituciones se omiten cuando la preferencia está apagada',
    () async {
      final conInstituciones = await load(institutions: true);
      final sinInstituciones = await load(institutions: false);

      List<String> metroLinea3(List<TransportsModel> transports) {
        final metro = transports.firstWhere((t) => t.name == 'Metro');
        return metro.lines.firstWhere((l) => l.name == 'Línea 3').stations;
      }

      expect(metroLinea3(conInstituciones), contains('Niños Héroes/PJ CDMX'));
      expect(metroLinea3(sinInstituciones), contains('Niños Héroes'));
      expect(
        metroLinea3(sinInstituciones),
        isNot(contains('Niños Héroes/PJ CDMX')),
      );
    },
  );

  test('RTP expone avenidas en lugar de estaciones planas', () async {
    final transports = await load();
    final rtp = transports.firstWhere((t) => t.name == 'RTP');
    final conAvenidas = rtp.lines.where((l) => l.hasAvenues).toList();

    expect(conAvenidas, isNotEmpty);
    expect(conAvenidas.first.stations, isEmpty);
    expect(conAvenidas.first.avenues, isNotEmpty);
  });

  test('ninguna línea mezcla estaciones planas y avenidas', () async {
    final transports = await load();
    for (final transport in transports) {
      for (final line in transport.lines) {
        if (line.hasAvenues) {
          expect(
            line.stations,
            isEmpty,
            reason: '${transport.name} / ${line.name}',
          );
        }
      }
    }
  });

  test('el catálogo de detección cubre todos los transportes de la base', () async {
    final transports = await load();
    final catalogNames = nearbyStationTransports.map((t) => t.name).toSet();

    expect(nearbyStationTransports.length, transports.length);
    for (final transport in transports) {
      expect(
        catalogNames.contains(transport.name),
        isTrue,
        reason: transport.name,
      );
    }
  });

  test('las estaciones cercanas se leen de la base', () async {
    final stations = await MovilidadDbRepository.instance.loadAllStations();

    expect(stations, isNotEmpty);
    expect(stations.map((s) => s.name), contains('Pantitlán'));
    expect(stations.every((s) => s.latitude != 0 && s.longitude != 0), isTrue);
  });

  test('nearestStationWithin devuelve el transporte de la estación', () async {
    final stations = await StationsRepository.loadAllStations();
    final origin = stations.first;

    final nearest = await StationsRepository.nearestStationWithin(
      latitude: origin.latitude,
      longitude: origin.longitude,
      maxMeters: StationsRepository.nearbyStationMaxMeters,
    );

    expect(nearest, isNotNull);
    expect(nearest!.name, isNotEmpty);
    expect(nearest.system, isNotEmpty);
  });

  test('nearestStationWithin devuelve null si no hay estación cerca', () async {
    final nearest = await StationsRepository.nearestStationWithin(
      latitude: 0,
      longitude: 0,
      maxMeters: StationsRepository.nearbyStationMaxMeters,
    );

    expect(nearest, isNull);
  });

  test('la carga incluye las paradas de los transportes condicionados', () async {
    final stations = await StationsRepository.loadAllStations();

    expect(stations.any((s) => s.system == 'RTP'), isTrue);
    expect(
      stations.any((s) => s.system == 'Corredores Concesionados'),
      isTrue,
    );
  });

  test('nearestStationWithin solo considera los sistemas permitidos', () async {
    final stations = await StationsRepository.loadAllStations();
    final rtpStation = stations.firstWhere((s) => s.system == 'RTP');

    final withRtp = await StationsRepository.nearestStationWithin(
      latitude: rtpStation.latitude,
      longitude: rtpStation.longitude,
      maxMeters: StationsRepository.nearbyStationMaxMeters,
      allowedSystems: {'RTP'},
    );
    final withoutRtp = await StationsRepository.nearestStationWithin(
      latitude: rtpStation.latitude,
      longitude: rtpStation.longitude,
      maxMeters: StationsRepository.nearbyStationMaxMeters,
      allowedSystems: {'Metro'},
    );

    expect(withRtp, isNotNull);
    expect(withRtp!.system, 'RTP');
    expect(withoutRtp?.system == 'RTP', isFalse);
  });

  test('loadLineDirection invierte la ida en líneas simétricas', () async {
    final transports = await load();
    final metro = transports.firstWhere((t) => t.name == 'Metro');
    final linea3 = metro.lines.firstWhere((l) => l.name == 'Línea 3');

    final regreso = await MovilidadDbRepository.instance.loadLineDirection(
      line: linea3,
      direction: 1,
      showInstitutionsName: true,
    );

    expect(regreso.id, linea3.id);
    expect(regreso.stations, linea3.stations.reversed.toList());
  });

  test(
    'loadLineDirection lee la dirección guardada en líneas asimétricas',
    () async {
      final transports = await load();
      final trolebus = transports.firstWhere((t) => t.name == 'Trolebús');
      final linea1 = trolebus.lines.firstWhere(
        (l) => l.name.startsWith('Línea 1 '),
      );

      final regreso = await MovilidadDbRepository.instance.loadLineDirection(
        line: linea1,
        direction: 1,
        showInstitutionsName: true,
      );

      //La vuelta empieza en la terminal opuesta...
      expect(regreso.stations.first, linea1.stations.last);
      //...y no es un simple reverso de la ida (paradas intermedias distintas).
      expect(
        regreso.stations,
        isNot(equals(linea1.stations.reversed.toList())),
      );
    },
  );

  test('loadLineDirection conserva las avenidas al invertir', () async {
    final transports = await load();
    final rtp = transports.firstWhere((t) => t.name == 'RTP');
    final conAvenidas = rtp.lines.firstWhere((l) => l.hasAvenues);

    final regreso = await MovilidadDbRepository.instance.loadLineDirection(
      line: conAvenidas,
      direction: 1,
      showInstitutionsName: true,
    );

    expect(regreso.hasAvenues, isTrue);
    expect(regreso.avenues, isNotEmpty);
    expect(regreso.stations, isEmpty);
  });

  test('Cablebús muestra el destino en el nombre de la línea', () async {
    final transports = await load();
    final cablebus = transports.firstWhere((t) => t.name == 'Cablebús');
    final names = cablebus.lines.map((l) => l.name).toList();

    expect(names, contains('Línea 1 (Indios Verdes a Cuautepec)'));
    expect(names, contains('Línea 2 (Constitución de 1917 a Santa Marta)'));
    expect(
      names,
      contains('Línea 3 (Los Pinos / Constituyentes a Vasco de Quiroga)'),
    );
  });

  test(
    'recopia la base si el contenido cambió aunque el tamaño sea igual',
    () async {
      await load();

      final file = File('${tempDir.path}/movilidadIntegrada.db');
      expect(file.existsSync(), isTrue);
      final original = await file.readAsBytes();

      // Simula una copia obsoleta: mismo tamaño, distinto contenido.
      final corrupted = Uint8List.fromList(original);
      corrupted[original.length - 1] ^= 0xFF;
      await file.writeAsBytes(corrupted, flush: true);
      expect(file.lengthSync(), original.length);

      // Al reabrir debe restaurar el contenido del asset.
      MovilidadDbRepository.instance.resetForTesting();
      await load();

      expect(await file.readAsBytes(), equals(original));
    },
  );
}
