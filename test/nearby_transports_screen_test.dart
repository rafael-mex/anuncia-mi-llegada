import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/nearby_station_transport.dart';
import 'package:anuncia_mi_llegada/presentation/screens/settings/nearby_transports_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpScreen(WidgetTester tester) async {
  // Superficie alta para que las 11 casillas se construyan sin scrolling.
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(const MaterialApp(home: NearbyTransportsScreen()));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  setUp(() async {
    await PreferencesService.setNearbyStationSystems(
      defaultNearbyStationSystems,
    );
  });

  testWidgets('muestra el aviso y todas las casillas', (tester) async {
    await _pumpScreen(tester);

    expect(find.text(nearbyTransportWarning), findsOneWidget);
    for (final transport in nearbyStationTransports) {
      expect(
        find.byKey(ValueKey('nearby_checkbox_${transport.name}')),
        findsOneWidget,
      );
    }
  });

  testWidgets('permite elegir un condicionado con tres regulares', (
    tester,
  ) async {
    await PreferencesService.setNearbyStationSystems({
      'Metro',
      'Metrobús',
      'Trolebús',
    });
    await _pumpScreen(tester);

    final checkbox = find.byKey(const ValueKey('checkbox_RTP'));
    await tester.ensureVisible(checkbox);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();

    expect(
      PreferencesService.nearbyStationSystems.value.contains('RTP'),
      isTrue,
    );
  });

  testWidgets('cuatro regulares dejan el condicionado deshabilitado', (
    tester,
  ) async {
    await PreferencesService.setNearbyStationSystems({
      'Metro',
      'Metrobús',
      'Trolebús',
      'Cablebús',
    });
    await _pumpScreen(tester);

    final checkbox = find.byKey(const ValueKey('checkbox_RTP'));
    await tester.ensureVisible(checkbox);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();

    expect(
      PreferencesService.nearbyStationSystems.value.contains('RTP'),
      isFalse,
    );
    expect(find.textContaining('Máximo un transporte'), findsWidgets);
  });

  testWidgets('"Seleccionar todo" marca los 9 transportes normales', (
    tester,
  ) async {
    await PreferencesService.setNearbyStationSystems({
      'Metro',
      'Metrobús',
      'RTP',
    });
    await _pumpScreen(tester);

    await tester.tap(
      find.byKey(const ValueKey('select_all_nearby_transports')),
    );
    await tester.pumpAndSettle();

    expect(
      PreferencesService.nearbyStationSystems.value,
      defaultNearbyStationSystems,
    );
  });

  testWidgets('el botón de no detectar deja la selección vacía', (
    tester,
  ) async {
    await _pumpScreen(tester);

    await tester.tap(find.byKey(const ValueKey('clear_all_nearby_transports')));
    await tester.pumpAndSettle();

    expect(PreferencesService.nearbyStationSystems.value, isEmpty);
  });

  testWidgets('un cuarto regular desactiva el condicionado y avisa', (
    tester,
  ) async {
    await PreferencesService.setNearbyStationSystems({
      'Metro',
      'Metrobús',
      'Trolebús',
      'RTP',
    });
    await _pumpScreen(tester);

    final checkbox = find.byKey(const ValueKey('checkbox_Cablebús'));
    await tester.ensureVisible(checkbox);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();

    final selected = PreferencesService.nearbyStationSystems.value;
    expect(selected.contains('RTP'), isFalse);
    expect(selected.contains('Cablebús'), isTrue);
    expect(find.textContaining('Se desactivó RTP'), findsOneWidget);
  });
}
