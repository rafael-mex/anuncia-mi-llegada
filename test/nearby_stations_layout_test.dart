import 'package:anuncia_mi_llegada/data/models/nearby_station.dart';
import 'package:anuncia_mi_llegada/data/models/station_point.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/layouts/nearby_stations_screen_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('siempre muestra la distancia en metros', () {
    expect(NearbyStationsList.formatDistance(120.4), '120 m');
    expect(NearbyStationsList.formatDistance(1500), '1500 m');
  });

  testWidgets(
    'muestra distancia, transporte, línea y dos botones por estación',
    (tester) async {
      final station = NearbyStation(
        station: const StationPoint(
          name: 'Pantitlán',
          system: 'Metro',
          line: 'Línea 1',
          latitude: 19.4,
          longitude: -99.0,
        ),
        distanceMeters: 85,
      );
      NearbyStation? sent;
      NearbyStation? directed;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NearbyStationsList(
              stations: [station],
              onSend: (item) => sent = item,
              onDirections: (item) => directed = item,
            ),
          ),
        ),
      );

      expect(find.text('Pantitlán'), findsOneWidget);
      expect(find.text('85 m · Metro - Línea 1'), findsOneWidget);

      final send = find.byKey(const ValueKey('nearby_station_send_0'));
      final directions = find.byKey(
        const ValueKey('nearby_station_directions_0'),
      );
      expect(send, findsOneWidget);
      expect(directions, findsOneWidget);
      expect(
        tester.getCenter(send).dx,
        lessThan(tester.getCenter(directions).dx),
      );

      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(sent, same(station));
      expect(directed, isNull);

      await tester.tap(directions);
      await tester.pumpAndSettle();
      expect(directed, same(station));
    },
  );

  testWidgets('tocar el nombre de la estación no ejecuta ninguna acción', (
    tester,
  ) async {
    var calls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NearbyStationsList(
            stations: [
              NearbyStation(
                station: const StationPoint(
                  name: 'Pantitlán',
                  system: 'Metro',
                  latitude: 19.4,
                  longitude: -99.0,
                ),
                distanceMeters: 85,
              ),
            ],
            onSend: (_) => calls++,
            onDirections: (_) => calls++,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pantitlán'));
    await tester.pumpAndSettle();

    expect(calls, 0);
  });

  testWidgets('usa el ScrollController que recibe', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NearbyStationsList(
            stations: const [],
            onSend: (_) {},
            onDirections: (_) {},
            scrollController: controller,
          ),
        ),
      ),
    );

    expect(controller.hasClients, isTrue);
  });
}
