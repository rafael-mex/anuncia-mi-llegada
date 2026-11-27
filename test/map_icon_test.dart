import 'package:anuncia_mi_llegada/presentation/widgets/icons/map_icon.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Réplica mínima del `MaterialApp.router` de la app: el tema se deriva del
  /// mismo `ValueNotifier` que usa [MapIcon], así que alternar el notifier
  /// reproduce lo que ocurre en la aplicación real.
  Widget buildApp() => ValueListenableBuilder<ThemeMode>(
        valueListenable: isTrueDarkMode,
        builder: (context, mode, _) {
          return MaterialApp(
            theme: ThemeData(brightness: Brightness.light),
            darkTheme: ThemeData(brightness: Brightness.dark),
            themeMode: mode,
            home: const Scaffold(body: Center(child: MapIcon())),
          );
        },
      );

  Image mapIconImage(WidgetTester tester, String asset) => tester.widget<Image>(
        find.byKey(ValueKey<String>(asset)),
      );

  setUp(() => isTrueDarkMode.value = ThemeMode.light);
  tearDown(() => isTrueDarkMode.value = ThemeMode.light);

  testWidgets('MapIcon usa el recurso claro y mide 80x80', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pump();

    const asset = 'assets/icons/map_icon_w.png';
    final image = mapIconImage(tester, asset);

    expect((image.image as AssetImage).assetName, asset);
    expect(image.key, const ValueKey<String>(asset));
    expect(image.width, 80);
    expect(image.height, 80);
  });

  testWidgets('MapIcon usa el recurso oscuro en modo oscuro', (tester) async {
    isTrueDarkMode.value = ThemeMode.dark;
    await tester.pumpWidget(buildApp());
    await tester.pump();

    const asset = 'assets/icons/map_icon_dark.png';
    final image = mapIconImage(tester, asset);

    expect((image.image as AssetImage).assetName, asset);
    expect(image.key, const ValueKey<String>(asset));
    expect(image.width, 80);
    expect(image.height, 80);
  });

  testWidgets('MapIcon cambia de recurso al alternar el tema en caliente', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pump();

    const lightAsset = 'assets/icons/map_icon_w.png';
    const darkAsset = 'assets/icons/map_icon_dark.png';

    expect((mapIconImage(tester, lightAsset).image as AssetImage).assetName,
        lightAsset);

    isTrueDarkMode.value = ThemeMode.dark;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    // Se busca por clave porque el AnimatedSwitcher mantiene el hijo saliente
    // mientras termina su animación de salida.
    expect(find.byKey(const ValueKey<String>(darkAsset)), findsOneWidget);
    expect((mapIconImage(tester, darkAsset).image as AssetImage).assetName,
        darkAsset);

    isTrueDarkMode.value = ThemeMode.light;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.byKey(const ValueKey<String>(lightAsset)), findsOneWidget);
    expect((mapIconImage(tester, lightAsset).image as AssetImage).assetName,
        lightAsset);
  });
}
