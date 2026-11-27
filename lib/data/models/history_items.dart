import 'dart:convert';

class HistoryItems {
  final String id;
  final String stationName;
  final String transportAndLineName;

  /// Transporte y línea guardados por separado para poder reconstruir el
  /// mensaje con la configuración vigente al reenviar.
  final String transportName;
  final String lineName;
  final String category;
  final DateTime messageTime;

  HistoryItems({
    required this.id,
    required this.stationName,
    required this.transportAndLineName,
    this.transportName = '',
    this.lineName = '',
    required this.category,
    required this.messageTime,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'stationName': stationName,
      'transportAndLineName': transportAndLineName,
      'transportName': transportName,
      'lineName': lineName,
      'category': category,
      'messageTime': messageTime.toIso8601String(),
    };
  }

  /// Extrae transporte y línea del subtítulo de registros guardados por
  /// versiones anteriores, que no tenían los campos estructurados.
  static (String, String) _parseLegacyTransport(String subtitle) {
    final match = RegExp(r'^Transporte:\s*(.*?)\s+-\s+(.*)$').firstMatch(subtitle);
    if (match == null) return ('', '');
    return (match.group(1) ?? '', match.group(2) ?? '');
  }

  factory HistoryItems.fromMap(Map<String, dynamic> map) {
    final subtitle = map['transportAndLineName'] as String? ?? '';
    final legacy = _parseLegacyTransport(subtitle);

    return HistoryItems(
      id: map['id'] ?? '',
      stationName: map['stationName'] ?? '',
      transportAndLineName: subtitle,
      transportName: map['transportName'] as String? ?? legacy.$1,
      lineName: map['lineName'] as String? ?? legacy.$2,
      category: map['category'] ?? 'TODOS',
      messageTime: DateTime.parse(map['messageTime']),
    );
  }
  String toJson() => json.encode(toMap());
  factory HistoryItems.fromJson(String source) =>
      HistoryItems.fromMap(json.decode(source));
}
