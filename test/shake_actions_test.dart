import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/config/shake/shake_action.dart';
import 'package:anuncia_mi_llegada/config/shake/shake_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime moment;

  setUp(() {
    moment = DateTime(2026, 1, 1);
    ShakeActions.resetForTesting();
    ShakeActions.now = () => moment;
    PreferencesService.shakeAction.value = ShakeAction.none.key;
    PreferencesService.isTrueDarkMode.value = ThemeMode.light;
  });

  tearDown(() {
    ShakeActions.resetForTesting();
    ShakeActions.now = DateTime.now;
    PreferencesService.shakeAction.value = ShakeAction.none.key;
    PreferencesService.isTrueDarkMode.value = ThemeMode.system;
  });

  test('sin acción configurada la sacudida no hace nada', () {
    ShakeActions.onShake();

    expect(PreferencesService.isTrueDarkMode.value, ThemeMode.light);
  });

  test('alterna el tema una vez por sacudida, con debounce', () {
    PreferencesService.shakeAction.value = ShakeAction.toggleTheme.key;

    ShakeActions.onShake();
    expect(PreferencesService.isTrueDarkMode.value, ThemeMode.dark);

    ShakeActions.onShake();
    expect(PreferencesService.isTrueDarkMode.value, ThemeMode.dark);

    moment = moment.add(const Duration(seconds: 3));
    ShakeActions.onShake();
    expect(PreferencesService.isTrueDarkMode.value, ThemeMode.light);
  });

  test('las acciones del selector usan los callbacks registrados', () {
    var backCount = 0;
    var resetCount = 0;
    ShakeActions.registerSelectorHandlers(
      ShakeSelectorHandlers(
        canGoBack: () => true,
        onBack: () => backCount++,
        canReset: () => true,
        onReset: () => resetCount++,
        canReverse: () => false,
        onReverse: () async {},
      ),
    );

    PreferencesService.shakeAction.value = ShakeAction.selectorBack.key;
    ShakeActions.onShake();
    expect(backCount, 1);

    moment = moment.add(const Duration(seconds: 3));
    PreferencesService.shakeAction.value = ShakeAction.selectorReset.key;
    ShakeActions.onShake();
    expect(resetCount, 1);
  });

  test('una acción no disponible no ejecuta el callback', () {
    var reverseCount = 0;
    ShakeActions.registerSelectorHandlers(
      ShakeSelectorHandlers(
        canGoBack: () => false,
        onBack: () {},
        canReset: () => false,
        onReset: () {},
        canReverse: () => false,
        onReverse: () async {
          reverseCount++;
        },
      ),
    );
    PreferencesService.shakeAction.value = ShakeAction.selectorReverse.key;

    ShakeActions.onShake();

    expect(reverseCount, 0);
  });
}
