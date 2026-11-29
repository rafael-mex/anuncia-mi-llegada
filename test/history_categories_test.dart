import 'package:anuncia_mi_llegada/data/models/nearby_station_transport.dart';
import 'package:anuncia_mi_llegada/presentation/screens/history_screen/history_screen.dart';
import 'package:anuncia_mi_llegada/utils/station_message_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el filtro del historial cubre todos los transportes detectables', () {
    for (final transport in nearbyStationTransports) {
      expect(
        historyCategories,
        contains(transportCategory(transport.name)),
        reason: 'Falta la categoría de ${transport.name} en el historial',
      );
    }
  });

  test('incluye las categorías de Corredores, Pumabús y RTP', () {
    expect(historyCategories, contains('CORREDORES'));
    expect(historyCategories, contains('PUMABÚS'));
    expect(historyCategories, contains('RTP'));
  });
}
