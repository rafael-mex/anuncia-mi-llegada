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

  testWidgets('muestra distancia, transporte y línea y permite elegir', (
    tester,
  ) async {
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
    NearbyStation? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NearbyStationsList(
            stations: [station],
            onTap: (item) => selected = item,
          ),
        ),
      ),
    );

    expect(find.text('Pantitlán'), findsOneWidget);
    expect(find.text('85 m · Metro - Línea 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nearby_station_0')));
    await tester.pumpAndSettle();

    expect(selected, same(station));
  });

  testWidgets('usa el ScrollController que recibe', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NearbyStationsList(
            stations: const [],
            onTap: (_) {},
            scrollController: controller,
          ),
        ),
      ),
    );

    expect(controller.hasClients, isTrue);
  });
}
