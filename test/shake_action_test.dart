import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/config/shake/shake_action.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'shake_action': ShakeAction.sos.key,
    });
    await PreferencesService.init();
  });

  test('carga la acción guardada al iniciar', () {
    expect(PreferencesService.shakeAction.value, ShakeAction.sos.key);
  });

  test('guarda la acción elegida', () async {
    await PreferencesService.setShakeAction(ShakeAction.toggleTheme.key);

    expect(PreferencesService.shakeAction.value, ShakeAction.toggleTheme.key);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('shake_action'), ShakeAction.toggleTheme.key);
  });

  test('normaliza claves desconocidas a ninguna', () async {
    await PreferencesService.setShakeAction('telegram');

    expect(PreferencesService.shakeAction.value, ShakeAction.none.key);
  });

  test('todas las acciones tienen clave y etiqueta', () {
    for (final action in ShakeAction.values) {
      expect(action.key, isNotEmpty);
      expect(action.label, isNotEmpty);
      expect(ShakeAction.fromKey(action.key), action);
    }
  });

  test('las ocho acciones aparecen en el orden acordado', () {
    expect(
      ShakeAction.values.map((action) => action.label).toList(),
      [
        'Ninguna',
        'Visualizar estaciones cercanas a mí',
        'Usar mi ubicación actual',
        'Mensaje SOS',
        'Retroceder un paso del selector',
        'Reiniciar selector',
        'Voltear dirección de las estaciones',
        'Alternar tema',
        'Reenviar último mensaje',
      ],
    );
  });
}
