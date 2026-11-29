import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/history_items.dart';
import 'package:anuncia_mi_llegada/presentation/screens/history_screen/history_screen.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:anuncia_mi_llegada/utils/sos_message_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  testWidgets('el historial muestra solo la frase del SOS en rojo', (
    tester,
  ) async {
    PreferencesService.historyList.value = [
      HistoryItems(
        id: 'sos',
        stationName: '$sosMessagePrefix\nCoordenadas: 19.4, -99.0',
        transportAndLineName: 'Mensaje SOS',
        category: 'SOS',
        messageTime: DateTime(2026),
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HistoryScreen())),
    );
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(find.text(sosMessagePrefix));

    expect(title.style?.color, AppTheme.sosRed);
    expect(find.textContaining('Coordenadas'), findsNothing);
  });

  testWidgets('un mensaje normal se pinta sin span rojo', (tester) async {
    PreferencesService.historyList.value = [
      HistoryItems(
        id: 'metro',
        stationName: 'Ya estoy en la estación del Metro: Pantitlán',
        transportAndLineName: 'Transporte: Metro',
        category: 'METRO',
        messageTime: DateTime(2026),
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HistoryScreen())),
    );
    await tester.pumpAndSettle();

    final rich = tester.widget<RichText>(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('Pantitlán'),
      ),
    );

    expect((rich.text as TextSpan).children, isNull);
  });
}
