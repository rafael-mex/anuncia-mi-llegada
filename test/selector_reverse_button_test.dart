import 'package:anuncia_mi_llegada/data/models/mi_model.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/buttons/reverse_button.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/selector/selector_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final line = LinesModel(
    id: 1,
    name: 'Línea 1',
    lineNameInMessage: 'línea 1',
    stations: const ['A', 'B', 'C'],
  );

  Future<void> pumpSelector(
    WidgetTester tester, {
    required SelectorStep step,
    int direction = 0,
    bool isReversing = false,
    VoidCallback? onReverse,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SelectorWidget(
            step: step,
            transports: const [],
            transport: null,
            line: line,
            avenue: null,
            direction: direction,
            isReversing: isReversing,
            onReverse: onReverse,
            onTransportSelected: (_) {},
            onLineSelected: (_) {},
            onAvenueSelected: (_) {},
            onCustomLocationTap: () {},
            onLineOnlySelected: (_) {},
            onStationSelected: (line, station) {},
          ),
        ),
      ),
    );
  }

  testWidgets('el botón de reversa aparece solo en el paso de estaciones', (
    tester,
  ) async {
    await pumpSelector(tester, step: SelectorStep.stations, onReverse: () {});
    await tester.pumpAndSettle();
    expect(find.byType(ReverseButton), findsOneWidget);

    for (final step in [
      SelectorStep.transports,
      SelectorStep.lines,
      SelectorStep.avenues,
    ]) {
      await pumpSelector(tester, step: step, onReverse: () {});
      await tester.pumpAndSettle();
      expect(find.byType(ReverseButton), findsNothing, reason: '$step');
    }
  });

  testWidgets('tocar el botón invoca onReverse', (tester) async {
    var taps = 0;
    await pumpSelector(
      tester,
      step: SelectorStep.stations,
      onReverse: () => taps++,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ReverseButton));
    expect(taps, 1);
  });

  testWidgets('mientras carga (isReversing) el botón no responde', (
    tester,
  ) async {
    var taps = 0;
    await pumpSelector(
      tester,
      step: SelectorStep.stations,
      isReversing: true,
      onReverse: () => taps++,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ReverseButton));
    expect(taps, 0);
  });

  testWidgets('sin onReverse no se muestra el botón', (tester) async {
    await pumpSelector(tester, step: SelectorStep.stations);
    await tester.pumpAndSettle();
    expect(find.byType(ReverseButton), findsNothing);
  });
}
