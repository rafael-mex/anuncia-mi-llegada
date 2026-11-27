import 'package:anuncia_mi_llegada/utils/sos_message_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el SOS incluye estación, dirección, coordenadas y enlace', () {
    final message = buildSosMessage(
      stationName: 'Pantitlán',
      transportName: 'Metro',
      lineName: 'Línea 1',
      address: 'Av. Zaragoza, CDMX',
      latitude: 19.432608,
      longitude: -99.133209,
    );

    expect(message, startsWith('¡Me encuentro en peligro!'));
    expect(message, contains('Estación: Pantitlán (Metro - Línea 1)'));
    expect(message, contains('Dirección: Av. Zaragoza, CDMX'));
    expect(message, contains('Coordenadas: 19.432608, -99.133209'));
    expect(
      message,
      contains(
        'Google Maps: https://www.google.com/maps/search/'
        '?api=1&query=19.432608,-99.133209',
      ),
    );
  });

  test('sin dirección se omiten solo esas líneas', () {
    final message = buildSosMessage(latitude: 1.5, longitude: -2.5);

    expect(message, isNot(contains('Dirección:')));
    expect(message, isNot(contains('Estación:')));
    expect(message, contains('Coordenadas: 1.500000, -2.500000'));
    expect(message, contains('Google Maps:'));
  });

  test('el enlace de estaciones abre instrucciones', () {
    expect(
      googleMapsDirectionsLink(latitude: 19.1, longitude: -99.2),
      'https://www.google.com/maps/dir/?api=1&destination=19.100000,-99.200000',
    );
  });
}
