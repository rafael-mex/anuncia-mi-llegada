import 'package:anuncia_mi_llegada/data/models/history_items.dart';
import 'package:anuncia_mi_llegada/utils/station_message_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildStationMessage', () {
    test('incluye el transporte cuando la preferencia está activa', () {
      expect(
        buildStationMessage(
          messageBody: 'Ya estoy en',
          stationName: 'Velódromo',
          showTransportName: true,
          transportName: 'Metro',
          lineName: 'Línea 2',
        ),
        'Ya estoy en la estación del Metro: Velódromo',
      );
    });

    test('omite el transporte cuando la preferencia está apagada', () {
      expect(
        buildStationMessage(
          messageBody: 'Ya estoy en',
          stationName: 'Velódromo',
          showTransportName: false,
          transportName: 'Metro',
          lineName: 'Línea 2',
        ),
        'Ya estoy en Velódromo',
      );
    });

    test('usa el nombre de línea para los trenes del Valle de México', () {
      expect(
        buildStationMessage(
          messageBody: 'Ya estoy en',
          stationName: 'San Rafael',
          showTransportName: true,
          transportName: 'Trenes del Valle de México',
          lineName: 'Línea 1 (Observatorio - Politécnico)',
        ),
        'Ya estoy en la estación del tren Línea 1: San Rafael',
      );
    });

    test('no incluye el transporte si no hay nombre de transporte', () {
      expect(
        buildStationMessage(
          messageBody: 'Ya estoy en',
          stationName: 'Velódromo',
          showTransportName: true,
        ),
        'Ya estoy en Velódromo',
      );
    });
  });

  group('reenvío desde el historial', () {
    final legacyRecord = HistoryItems.fromJson(
      '{"id":"1","stationName":"Velódromo",'
      '"transportAndLineName":"Transporte: Metro - Línea 2",'
      '"category":"METRO","messageTime":"2026-01-01T10:00:00.000"}',
    );

    test('registros antiguos recuperan transporte y línea del subtítulo', () {
      expect(legacyRecord.transportName, 'Metro');
      expect(legacyRecord.lineName, 'Línea 2');
    });

    test('respeta la preferencia vigente aunque al guardar estuviera apagada', () {
      final message = buildStationMessage(
        messageBody: 'Ya estoy en',
        stationName: legacyRecord.stationName,
        showTransportName: true,
        transportName: legacyRecord.transportName,
        lineName: legacyRecord.lineName,
      );

      expect(message, 'Ya estoy en la estación del Metro: Velódromo');
    });

    test('si la preferencia está apagada el reenvío no incluye transporte', () {
      final message = buildStationMessage(
        messageBody: 'Ya estoy en',
        stationName: legacyRecord.stationName,
        showTransportName: false,
        transportName: legacyRecord.transportName,
        lineName: legacyRecord.lineName,
      );

      expect(message, 'Ya estoy en Velódromo');
    });

    test('el subtítulo con guiones dentro de la línea se parsea correctamente', () {
      final record = HistoryItems.fromJson(
        '{"id":"2","stationName":"Chalco",'
        '"transportAndLineName":"Transporte: Mexibús - Línea 11 (Chalco - Santa Marta)",'
        '"category":"MEXIBÚS","messageTime":"2026-01-01T10:00:00.000"}',
      );

      expect(record.transportName, 'Mexibús');
      expect(record.lineName, 'Línea 11 (Chalco - Santa Marta)');
    });
  });

  test('transportCategory mapea los sistemas conocidos', () {
    expect(transportCategory('Metro'), 'METRO');
    expect(transportCategory('Trenes del Valle de México'), 'TRENES V.M');
    expect(transportCategory('Sistema nuevo'), 'UBI.PERSONALIZADA');
  });

  test('transportCategory mapea los transportes agregados recientemente', () {
    expect(transportCategory('Corredores Concesionados'), 'CORREDORES');
    expect(transportCategory('Pumabús'), 'PUMABÚS');
    expect(transportCategory('RTP'), 'RTP');
  });
}
