import 'package:anuncia_mi_llegada/config/menu/custom_location_items.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildCustomLocationMessage', () {
    test('incluye el transporte cuando la preferencia está activa', () {
      expect(
        buildCustomLocationMessage(
          messageBody: 'Ya estoy en',
          locationText: 'Velódromo',
          showTransportName: true,
          transport: 'Metro',
        ),
        'Ya estoy en la estación del Metro: Velódromo',
      );
    });

    test('omite el transporte cuando la preferencia está apagada', () {
      expect(
        buildCustomLocationMessage(
          messageBody: 'Ya estoy en',
          locationText: 'Velódromo',
          showTransportName: false,
          transport: 'Metro',
        ),
        'Ya estoy en Velódromo',
      );
    });

    test('no incluye transporte si no se detectó una estación', () {
      expect(
        buildCustomLocationMessage(
          messageBody: 'Ya estoy en',
          locationText: 'Calle Ignacio Allende 15, Coyoacán',
          showTransportName: true,
        ),
        'Ya estoy en Calle Ignacio Allende 15, Coyoacán',
      );
    });

    test('ignora un transporte vacío', () {
      expect(
        buildCustomLocationMessage(
          messageBody: 'Ya estoy en',
          locationText: 'Velódromo',
          showTransportName: true,
          transport: '   ',
        ),
        'Ya estoy en Velódromo',
      );
    });
  });
}
