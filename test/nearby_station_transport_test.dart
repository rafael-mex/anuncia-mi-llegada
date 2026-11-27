import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/nearby_station_transport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('catálogo de transportes cercanos', () {
    test('los 9 históricos son regulares y RTP/Corredores condicionados', () {
      expect(defaultNearbyStationSystems.length, 9);
      expect(defaultNearbyStationSystems.contains('Metro'), isTrue);
      expect(
        defaultNearbyStationSystems.any(isConditionalNearbyTransport),
        isFalse,
      );
      expect(isConditionalNearbyTransport('RTP'), isTrue);
      expect(isConditionalNearbyTransport('Corredores Concesionados'), isTrue);
    });

    test('el aviso usa el texto acordado', () {
      expect(
        nearbyTransportWarning,
        'Los siguientes transportes, al tener una gran cantidad de paradas, '
        'solamente se podrán elegire solo uno de ellos si y solo si no has '
        'elegido tres transportes de los que aparecen antes.',
      );
    });
  });

  group('normalizeNearbyStationSystems', () {
    test('descarta nombres que no están en el catálogo', () {
      expect(normalizeNearbyStationSystems({'Metro', 'Inventado'}), {'Metro'});
    });

    test('deja un solo condicionado, el primero del catálogo', () {
      expect(
        normalizeNearbyStationSystems({
          'Metro',
          'RTP',
          'Corredores Concesionados',
        }),
        {'Metro', 'RTP'},
      );
    });

    test('quita el condicionado si hay más de tres transportes regulares', () {
      expect(
        normalizeNearbyStationSystems({
          'Metro',
          'Metrobús',
          'Trolebús',
          'Cablebús',
          'RTP',
        }),
        {'Metro', 'Metrobús', 'Trolebús', 'Cablebús'},
      );
    });

    test('tres regulares con un condicionado se conservan', () {
      expect(
        normalizeNearbyStationSystems({'Metro', 'Metrobús', 'Trolebús', 'RTP'}),
        {'Metro', 'Metrobús', 'Trolebús', 'RTP'},
      );
    });
  });

  group('migración de la preferencia', () {
    test(
      'el interruptor antiguo apagado deja la detección sin transportes',
      () {
        expect(
          PreferencesService.resolveNearbyStationSystems(null, false),
          isEmpty,
        );
      },
    );

    test('el interruptor antiguo encendido conserva los 9 transportes', () {
      expect(
        PreferencesService.resolveNearbyStationSystems(null, true),
        defaultNearbyStationSystems,
      );
      expect(
        PreferencesService.resolveNearbyStationSystems(null, null),
        defaultNearbyStationSystems,
      );
    });

    test('la lista nueva manda y se normaliza', () {
      expect(
        PreferencesService.resolveNearbyStationSystems([
          'Metro',
          'RTP',
          'Corredores Concesionados',
          'Inventado',
        ], false),
        {'Metro', 'RTP'},
      );
    });
  });

  group('canToggleNearbyStationSystem', () {
    test('un condicionado ya marcado siempre se puede desmarcar', () {
      expect(canToggleNearbyStationSystem({'Metro', 'RTP'}, 'RTP'), isTrue);
    });

    test('no permite dos condicionados a la vez', () {
      expect(
        canToggleNearbyStationSystem({'RTP'}, 'Corredores Concesionados'),
        isFalse,
      );
    });

    test('bloquea el condicionado cuando hay cuatro regulares', () {
      expect(
        canToggleNearbyStationSystem({
          'Metro',
          'Metrobús',
          'Trolebús',
          'Cablebús',
        }, 'RTP'),
        isFalse,
      );
    });

    test('los transportes regulares siempre se pueden marcar', () {
      expect(canToggleNearbyStationSystem({'RTP'}, 'Metro'), isTrue);
    });
  });

  group('toggleNearbyStationSystem', () {
    test('marcar un cuarto regular desactiva el condicionado', () {
      final result = toggleNearbyStationSystem({
        'Metro',
        'Metrobús',
        'Trolebús',
        'RTP',
      }, 'Cablebús');

      expect(result, {'Metro', 'Metrobús', 'Trolebús', 'Cablebús'});
    });

    test('no permite marcar un segundo condicionado', () {
      final result = toggleNearbyStationSystem({
        'Metro',
        'RTP',
      }, 'Corredores Concesionados');

      // El bloqueo impide marcar el segundo: hay que desmarcar el primero.
      expect(result, {'Metro', 'RTP'});

      final afterUncheck = toggleNearbyStationSystem(result, 'RTP');
      expect(afterUncheck, {'Metro'});

      final afterRecheck = toggleNearbyStationSystem(
        afterUncheck,
        'Corredores Concesionados',
      );
      expect(afterRecheck, {'Metro', 'Corredores Concesionados'});
    });

    test('una selección inválida se normaliza al alternar', () {
      final result = toggleNearbyStationSystem({
        'Metro',
        'Metrobús',
        'Trolebús',
        'Cablebús',
        'RTP',
      }, 'Mexibús');

      expect(result.contains('RTP'), isFalse);
      expect(result.contains('Mexibús'), isTrue);
      expect(result.length, 5);
    });
  });
}
