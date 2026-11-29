/// Construye el mensaje de emergencia que se comparte al confirmar la
/// sacudida configurada como SOS.
///
/// La dirección es opcional porque sin Internet no se puede geocodificar; las
/// coordenadas y el enlace de Maps siempre se incluyen para poder localizar a
/// la persona aunque no haya conexión.
const String sosMessagePrefix = '¡Me encuentro en peligro!';

String buildSosMessage({
  String? stationName,
  String? transportName,
  String? lineName,
  String? address,
  required double latitude,
  required double longitude,
}) {
  final buffer = StringBuffer(sosMessagePrefix);

  final station = stationName?.trim() ?? '';
  if (station.isNotEmpty) {
    final details = <String>[
      transportName?.trim() ?? '',
      lineName?.trim() ?? '',
    ].where((value) => value.isNotEmpty).join(' - ');
    buffer.writeln();
    buffer.write('Estación: $station');
    if (details.isNotEmpty) buffer.write(' ($details)');
    buffer.writeln();
  }

  final direction = address?.trim() ?? '';
  if (direction.isNotEmpty) {
    buffer.writeln('Dirección: $direction');
  }

  final position = _formatPosition(latitude, longitude);
  buffer.writeln('Coordenadas: $position');
  buffer.write(
    'Google Maps: ${googleMapsLink(latitude: latitude, longitude: longitude)}',
  );

  return buffer.toString();
}

String _formatPosition(double latitude, double longitude) =>
    '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';

/// Enlace que abre Google Maps en la ubicación indicada (para el SOS).
String googleMapsLink({required double latitude, required double longitude}) =>
    'https://www.google.com/maps/search/?api=1&query=${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';

/// Enlace que abre Google Maps con instrucciones hasta la estación elegida.
String googleMapsDirectionsLink({
  required double latitude,
  required double longitude,
}) =>
    'https://www.google.com/maps/dir/?api=1&destination=${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';
