/// Construye el mensaje de llegada a una estación o parada.
///
/// El nombre del transporte se decide **al enviar**, leyendo la preferencia
/// vigente. Así, reenviar una entrada del historial respeta la configuración
/// actual y no la que estaba activa cuando se guardó el registro.
String buildStationMessage({
  required String messageBody,
  required String stationName,
  required bool showTransportName,
  String? transportName,
  String? lineName,
}) {
  final station = stationName.trim();
  final transport = transportName?.trim() ?? '';

  if (!showTransportName || transport.isEmpty) {
    return '$messageBody $station';
  }

  final isTrain =
      transport.contains('Trenes') || transport.contains('Valle de México');
  if (isTrain && (lineName?.trim().isNotEmpty ?? false)) {
    final cleanLine = lineName!
        .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
        .trim();
    return '$messageBody la estación del tren $cleanLine: $station';
  }

  return '$messageBody la estación del $transport: $station';
}
