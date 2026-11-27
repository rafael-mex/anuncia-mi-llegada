import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/history_items.dart';
import 'package:anuncia_mi_llegada/utils/send_message_helper.dart';
import 'package:anuncia_mi_llegada/utils/station_message_helper.dart';

/// Reenvía un registro del historial y, si se envió, guarda una nueva entrada.
///
/// El texto de estaciones y paradas se reconstruye con la preferencia vigente;
/// los SOS ya guardan el mensaje completo y los de línea llevan otro formato.
/// Lo usan el historial y la acción de sacudida "Reenviar último mensaje".
Future<SendMessageResult> resendHistoryMessage(HistoryItems record) async {
  final messageBody = PreferencesService.messageBody.value;
  final String mensajeFinal;

  if (record.category == 'SOS') {
    mensajeFinal = record.stationName;
  } else if (record.category == 'LÍNEAS') {
    mensajeFinal = '$messageBody ${record.stationName}';
  } else {
    mensajeFinal = buildStationMessage(
      messageBody: messageBody,
      stationName: record.stationName,
      showTransportName: PreferencesService.willBeShowedTransportName.value,
      transportName: record.transportName,
      lineName: record.lineName,
    );
  }

  final result = await SendMessageHelper.sendMessage(mensajeFinal);
  if (result == SendMessageResult.success) {
    await PreferencesService.saveToHistoryItems(
      HistoryItems(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        stationName: record.stationName,
        transportAndLineName: record.transportAndLineName,
        transportName: record.transportName,
        lineName: record.lineName,
        category: record.category,
        messageTime: DateTime.now(),
      ),
    );
  }
  return result;
}
