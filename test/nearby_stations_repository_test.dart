import 'dart:io';

import 'package:anuncia_mi_llegada/data/repositories/movilidad_db_repository.dart';
import 'package:anuncia_mi_llegada/data/repositories/stations_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('nearby_stations_test');
    MovilidadDbRepository.instance
      ..resetForTesting()
      ..directoryProvider = () async => tempDir;
  });

  tearDown(() {
    MovilidadDbRepository.instance.resetForTesting();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('la lista se ordena por distancia y respeta el radio', () async {
    final stations = await StationsRepository.loadAllStations();
    final origin = stations.firstWhere((station) => station.latitude != 0);

    final nearby = await StationsRepository.nearestStationsWithin(
      latitude: origin.latitude,
      longitude: origin.longitude,
      maxMeters: 1000,
      allowedSystems: {origin.system},
    );

    expect(nearby, isNotEmpty);
    expect(nearby.first.station.name, isNotEmpty);
    expect(nearby.every((item) => item.distanceMeters <= 1000), isTrue);
    for (var i = 1; i < nearby.length; i++) {
      expect(nearby[i].distanceMeters >= nearby[i - 1].distanceMeters, isTrue);
    }
  });

  test('respeta el límite de estaciones', () async {
    final stations = await StationsRepository.loadAllStations();
    final origin = stations.first;

    final nearby = await StationsRepository.nearestStationsWithin(
      latitude: origin.latitude,
      longitude: origin.longitude,
      maxMeters: 1000,
      limit: 3,
      allowedSystems: {origin.system},
    );

    expect(nearby.length, lessThanOrEqualTo(3));
  });

  test('sin sistemas permitidos no devuelve estaciones', () async {
    final stations = await StationsRepository.loadAllStations();
    final origin = stations.first;

    final nearby = await StationsRepository.nearestStationsWithin(
      latitude: origin.latitude,
      longitude: origin.longitude,
      maxMeters: 1000,
      allowedSystems: const <String>{},
    );

    expect(nearby, isEmpty);
  });

  test('fuera del radio no devuelve estaciones', () async {
    final nearby = await StationsRepository.nearestStationsWithin(
      latitude: 0,
      longitude: 0,
      maxMeters: 1000,
    );

    expect(nearby, isEmpty);
  });

  test('las estaciones traen la línea cuando existe', () async {
    final stations = await StationsRepository.loadAllStations();

    expect(
      stations.any((station) => station.line?.isNotEmpty ?? false),
      isTrue,
    );
  });
}
