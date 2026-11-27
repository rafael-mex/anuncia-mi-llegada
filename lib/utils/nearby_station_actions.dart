import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/history_items.dart';
import 'package:anuncia_mi_llegada/data/models/station_point.dart';
import 'package:anuncia_mi_llegada/utils/platform_dialog_helper.dart';
import 'package:anuncia_mi_llegada/utils/send_message_helper.dart';
import 'package:anuncia_mi_llegada/utils/sos_message_helper.dart';
import 'package:anuncia_mi_llegada/utils/station_message_helper.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Acciones disponibles para una estación de la lista de estaciones cercanas.
///
/// Tanto la hoja que se abre al sacudir como la pantalla conservada usan estos
/// métodos para que enviar y abrir Maps se comporten igual en ambos lugares.
class NearbyStationActions {
  const NearbyStationActions._();

  /// Envía el mensaje de llegada y lo guarda en el historial si se envió.
  static Future<SendMessageResult> sendMessage(StationPoint station) async {
    final message = buildStationMessage(
      messageBody: PreferencesService.messageBody.value,
      stationName: station.name,
      showTransportName: PreferencesService.willBeShowedTransportName.value,
      transportName: station.system,
      lineName: station.line,
    );

    final result = await SendMessageHelper.sendMessage(message);
    if (result == SendMessageResult.success) {
      final line = station.line?.trim() ?? '';
      await PreferencesService.saveToHistoryItems(
        HistoryItems(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          stationName: station.name,
          transportAndLineName: line.isEmpty
              ? 'Transporte: ${station.system}'
              : 'Transporte: ${station.system} - $line',
          transportName: station.system,
          lineName: line,
          category: transportCategory(station.system),
          messageTime: DateTime.now(),
        ),
      );
    }
    return result;
  }

  /// Abre Google Maps con instrucciones hasta la estación indicada.
  static Future<bool> openInMaps(StationPoint station) async {
    final uri = Uri.parse(
      googleMapsDirectionsLink(
        latitude: station.latitude,
        longitude: station.longitude,
      ),
    );
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static void showMapsError(BuildContext context) {
    showPlatformMessage(
      context: context,
      title: 'No se pudo abrir Google Maps',
      message:
          'Revisa que tengas una app de mapas instalada o vuelve a intentarlo.',
    );
  }
}
