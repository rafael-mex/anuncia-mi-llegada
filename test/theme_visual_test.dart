import 'dart:io';

import 'package:anuncia_mi_llegada/config/router/app_router.dart';
import 'package:anuncia_mi_llegada/data/repositories/movilidad_db_repository.dart';
import 'package:anuncia_mi_llegada/main.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/shared/shared_buttons/settings_button.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> advance(
    WidgetTester tester, [
    Duration duration = const Duration(milliseconds: 700),
  ]) async {
    await tester.pump();
    await tester.pump(duration);
  }

  /// Las animaciones de 500 ms (AnimatedContainer, TweenAnimationBuilder,
  /// AnimatedSwitcher) necesitan unos frames extra en el entorno de pruebas.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
  }

  BoxDecoration? backgroundOf(WidgetTester tester) {
    // El fondo se anima con AnimatedContainer, no con un Container plano.
    final containers = tester.widgetList<AnimatedContainer>(
      find.byWidgetPredicate(
        (w) =>
            w is AnimatedContainer &&
            w.decoration is BoxDecoration &&
            ((w.decoration as BoxDecoration).color ==
                    AppTheme.backgroundColorLM ||
                (w.decoration as BoxDecoration).gradient ==
                    AppTheme.backgroundColorDM),
      ),
    );
    return containers.isEmpty
        ? null
        : containers.first.decoration as BoxDecoration?;
  }

  bool hasGearAsset(WidgetTester tester, String asset) =>
      tester.widgetList(find.byKey(ValueKey<String>(asset))).isNotEmpty;

  void resetGlobalState(WidgetTester tester) {
    addTearDown(() {
      isTrueDarkMode.value = ThemeMode.light;
      appRouter.go('/splash');
    });

    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
  }

  Future<void> reachTransportsScreen(WidgetTester tester) async {
    appRouter.go('/');
    await tester.runAsync(() async {
      await tester.pumpWidget(const AnunciaMiLlegadaApp());
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await advance(tester, const Duration(seconds: 1));
    await advance(tester, const Duration(seconds: 1));
  }

  late Directory tempDir;

  setUp(() {
    // En el entorno de pruebas no existe el plugin de `path_provider`: la base
    // SQLite se copia a un directorio temporal, igual que hace el test del
    // repositorio. Sin esto el selector no carga y no hay ListTiles.
    tempDir = Directory.systemTemp.createTempSync('theme_visual_test');
    MovilidadDbRepository.instance
      ..resetForTesting()
      ..directoryProvider = () async => tempDir;
  });

  tearDown(() {
    MovilidadDbRepository.instance.resetForTesting();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  testWidgets('Ruta real: configuración refleja el tema claro y oscuro', (
    tester,
  ) async {
    isTrueDarkMode.value = ThemeMode.light;
    resetGlobalState(tester);

    await reachTransportsScreen(tester);

    expect(backgroundOf(tester)?.color, AppTheme.backgroundColorLM);
    expect(backgroundOf(tester)?.gradient, isNull);

    await tester.tap(find.byType(SettingsButton));
    await advance(tester, const Duration(seconds: 1));

    // La sección vigente es APLICACIÓN y su encabezado usa el naranja del Metro
    // en ambos temas; el subtítulo sí toma el color del tema.
    expect(find.text('APLICACIÓN'), findsOneWidget);
    expect(
      hasGearAsset(tester, 'assets/icons/config_icons/gear_white.png'),
      isTrue,
    );
    expect(
      tester.widget<Text>(find.text('APLICACIÓN')).style?.color,
      AppTheme.metroStyle.color,
    );
    const lightSubtitleColor = Color.fromRGBO(91, 79, 79, 100);
    expect(
      tester
          .widget<Text>(
            find.text(
              'Modifica el aspecto y algunas de \nlas funciones de la app.',
            ),
          )
          .style
          ?.color,
      lightSubtitleColor,
    );

    // Al desplegar APLICACIÓN se muestran las opciones de apariencia actuales.
    await tester.tap(
      find.ancestor(
        of: find.text('APLICACIÓN'),
        matching: find.byType(InkWell),
      ),
    );
    await advance(tester);
    expect(find.text('Apariencia'), findsOneWidget);
    expect(find.text('Claro'), findsOneWidget);
    expect(find.text('Oscuro'), findsOneWidget);
    expect(find.text('Sistema'), findsOneWidget);

    isTrueDarkMode.value = ThemeMode.dark;
    await settle(tester);

    expect(
      hasGearAsset(tester, 'assets/icons/config_icons/gear_dark.png'),
      isTrue,
    );
    expect(backgroundOf(tester)?.gradient, AppTheme.backgroundColorDM);
    expect(backgroundOf(tester)?.color, isNull);
    expect(
      tester.widget<Text>(find.text('APLICACIÓN')).style?.color,
      AppTheme.metroStyle.color,
    );
    const darkSubtitleColor = Color.fromRGBO(151, 145, 145, 100);
    expect(
      tester
          .widget<Text>(
            find.text(
              'Modifica el aspecto y algunas de \nlas funciones de la app.',
            ),
          )
          .style
          ?.color,
      darkSubtitleColor,
    );
  });

  testWidgets('ReturnButton aparece al elegir transporte y alterna color con '
      'el tema', (tester) async {
    const lightColor = Color.fromRGBO(255, 186, 130, 1);
    const darkColor = Color.fromRGBO(73, 46, 25, 0.925);

    // El color del CustomButton se interpola con TweenAnimationBuilder: se
    // comprueba el valor destino del Tween, que no depende del frame exacto en
    // que se encuentre la animación durante la prueba.
    Color? returnButtonColor() => tester
        .widgetList<TweenAnimationBuilder<Color?>>(
          find.ancestor(
            of: find.text('Retroceder'),
            matching: find.byType(TweenAnimationBuilder<Color?>),
          ),
        )
        .first
        .tween
        .end;

    double returnButtonOpacity() => tester
        .widgetList<AnimatedOpacity>(
          find.ancestor(
            of: find.text('Retroceder'),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .first
        .opacity;

    isTrueDarkMode.value = ThemeMode.light;
    resetGlobalState(tester);

    await reachTransportsScreen(tester);

    // En el paso de transportes el botón está invisible; al elegir una opción
    // pasa al paso de líneas y se vuelve visible.
    expect(returnButtonOpacity(), 0.0);

    await tester.tap(find.byType(ListTile).first);
    await advance(tester, const Duration(seconds: 1));

    expect(returnButtonOpacity(), 1.0);
    expect(returnButtonColor(), lightColor);

    isTrueDarkMode.value = ThemeMode.dark;
    await advance(tester);
    expect(returnButtonColor(), darkColor);

    isTrueDarkMode.value = ThemeMode.light;
    await advance(tester);
    expect(returnButtonColor(), lightColor);
  });

  testWidgets('SettingsButton alterna ícono y fondo transparente', (
    tester,
  ) async {
    bool hasIcon(String assetPath) =>
        tester.widgetList(find.byKey(ValueKey<String>(assetPath))).isNotEmpty;

    bool hasTileBackground(Color color) => tester
        .widgetList<AnimatedContainer>(
          find.byWidgetPredicate(
            (w) =>
                w is AnimatedContainer &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).color == color,
          ),
        )
        .isNotEmpty;

    isTrueDarkMode.value = ThemeMode.light;
    resetGlobalState(tester);

    await reachTransportsScreen(tester);

    expect(hasIcon('assets/icons/config_icons/settings_Icon.svg'), isTrue);
    expect(hasTileBackground(Colors.white.withValues(alpha: 0.15)), isTrue);

    isTrueDarkMode.value = ThemeMode.dark;
    await advance(tester);

    expect(hasIcon('assets/icons/config_icons/settings_Icon_dark.svg'), isTrue);
    expect(hasTileBackground(Colors.transparent), isTrue);
  });
}
