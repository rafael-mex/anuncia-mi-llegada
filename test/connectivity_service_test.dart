import 'package:anuncia_mi_llegada/config/connectivity/connectivity_service.dart';
import 'package:anuncia_mi_llegada/config/menu/custom_location_items.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

MenuItem _item(NetworkRequirement requirement) => MenuItem(
      title: const Text('opción'),
      icon: const SizedBox(),
      widget: const SizedBox(),
      networkRequirement: requirement,
    );

void main() {
  setUp(() {
    ConnectivityService.isOnline.value = true;
    ConnectivityService.hasInternet.value = true;
  });

  tearDown(() {
    ConnectivityService.resetForTesting();
    ConnectivityService.isOnline.value = true;
    ConnectivityService.hasInternet.value = true;
  });

  group('ConnectivityService.hasInternet', () {
    test('interfaz activa pero sin Internet deja hasInternet en false', () async {
      ConnectivityService.setInternetProbeForTesting(() async => false);

      final result = await ConnectivityService.refreshInternet();

      expect(result, isFalse);
      expect(ConnectivityService.hasInternet.value, isFalse);
    });

    test('sin interfaz no se consulta el probador', () async {
      var called = false;
      ConnectivityService.setInternetProbeForTesting(() async {
        called = true;
        return true;
      });
      ConnectivityService.isOnline.value = false;

      final result = await ConnectivityService.refreshInternet();

      expect(result, isFalse);
      expect(called, isFalse);
      expect(ConnectivityService.hasInternet.value, isFalse);
    });

    test('hasInternet se recupera cuando la conexión vuelve', () async {
      ConnectivityService.setInternetProbeForTesting(() async => false);
      await ConnectivityService.refreshInternet();
      expect(ConnectivityService.hasInternet.value, isFalse);

      ConnectivityService.setInternetProbeForTesting(() async => true);
      final result = await ConnectivityService.refreshInternet();

      expect(result, isTrue);
      expect(ConnectivityService.hasInternet.value, isTrue);
    });
  });

  group('isCustomLocationItemDisabled', () {
    test('la ubicación manual nunca se desactiva por red', () {
      expect(
        isCustomLocationItemDisabled(
          _item(NetworkRequirement.none),
          hasInternet: false,
          nearbyDetectionEnabled: false,
        ),
        isFalse,
      );
    });

    test('el mapa se desactiva sin Internet aunque detecte estaciones', () {
      expect(
        isCustomLocationItemDisabled(
          _item(NetworkRequirement.online),
          hasInternet: false,
          nearbyDetectionEnabled: true,
        ),
        isTrue,
      );
    });

    test('ubicación actual sigue activa sin Internet si hay estación cercana', () {
      expect(
        isCustomLocationItemDisabled(
          _item(NetworkRequirement.onlineOrNearbyStation),
          hasInternet: false,
          nearbyDetectionEnabled: true,
        ),
        isFalse,
      );
    });

    test('ubicación actual se desactiva sin Internet ni estación cercana', () {
      expect(
        isCustomLocationItemDisabled(
          _item(NetworkRequirement.onlineOrNearbyStation),
          hasInternet: false,
          nearbyDetectionEnabled: false,
        ),
        isTrue,
      );
    });

    test('con Internet real todas las opciones están activas', () {
      for (final requirement in NetworkRequirement.values) {
        expect(
          isCustomLocationItemDisabled(
            _item(requirement),
            hasInternet: true,
            nearbyDetectionEnabled: false,
          ),
          isFalse,
        );
      }
    });
  });
}
