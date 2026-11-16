class TransportsModel {
  final String name;
  final List<LinesModel> lines;

  TransportsModel({required this.name, required this.lines});
}

class LinesModel {
  final int id;
  final String name;
  final String lineNameInMessage;
  final List<String> stations;
  final List<AvenuesModel> avenues;

  LinesModel({
    required this.id,
    required this.name,
    required this.lineNameInMessage,
    required this.stations,
    this.avenues = const [],
  });

  bool get hasAvenues => avenues.isNotEmpty;
}

class AvenuesModel {
  final String name;
  final List<String> stations;

  AvenuesModel({required this.name, required this.stations});
}
