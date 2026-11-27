import 'package:anuncia_mi_llegada/config/menu/settings_items.dart';
import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/config/shake/shake_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PreferencesService.init();
  });

  testWidgets('la opción está en Aplicación, bajo Localización', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: appSettingsItems.first.showedConfigurations!,
          ),
        ),
      ),
    );

    expect(find.text('Localización'), findsOneWidget);
    expect(find.text('Al sacudir el celular'), findsOneWidget);
    expect(find.text(ShakeAction.none.label), findsOneWidget);
    expect(PreferencesService.shakeAction.value, ShakeAction.none.key);
  });
}
