import 'package:anuncia_mi_llegada/utils/platform_dialog_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('showPlatformMessage muestra el aviso hasta confirmarlo', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showPlatformMessage(
                context: context,
                title: 'Aviso',
                message: 'Revisa tu conexión.',
              ),
              child: const Text('Mostrar aviso'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Mostrar aviso'));
    await tester.pumpAndSettle();

    expect(find.text('Aviso'), findsOneWidget);
    expect(find.text('Revisa tu conexión.'), findsOneWidget);
    expect(find.text('Aceptar'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    expect(find.text('Revisa tu conexión.'), findsOneWidget);

    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('Revisa tu conexión.'), findsNothing);
  });
}
