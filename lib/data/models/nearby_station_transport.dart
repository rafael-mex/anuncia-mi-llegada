/// Tipo de transporte para la detección de estación cercana.
enum NearbyTransportKind { regular, conditional }

class NearbyStationTransport {
  const NearbyStationTransport(this.name, this.kind);

  /// Debe coincidir exactamente con `system_label` en la base SQLite.
  final String name;
  final NearbyTransportKind kind;

  bool get isConditional => kind == NearbyTransportKind.conditional;
}

/// Catálogo de transportes detectables, en el orden en que se muestran.
///
/// Los primeros son los sistemas que siempre estuvieron disponibles; al final
/// van los condicionados. Para añadir un tercer transporte condicionado en el
/// futuro basta una entrada más aquí: las reglas ya son genéricas.
const nearbyStationTransports = <NearbyStationTransport>[
  NearbyStationTransport('Metro', NearbyTransportKind.regular),
  NearbyStationTransport('Metrobús', NearbyTransportKind.regular),
  NearbyStationTransport('Trolebús', NearbyTransportKind.regular),
  NearbyStationTransport('Cablebús', NearbyTransportKind.regular),
  NearbyStationTransport('Tren Ligero', NearbyTransportKind.regular),
  NearbyStationTransport('Mexibús', NearbyTransportKind.regular),
  NearbyStationTransport('Mexicable', NearbyTransportKind.regular),
  NearbyStationTransport(
    'Trenes del Valle de México',
    NearbyTransportKind.regular,
  ),
  NearbyStationTransport('Pumabús', NearbyTransportKind.regular),
  NearbyStationTransport('RTP', NearbyTransportKind.conditional),
  NearbyStationTransport(
    'Corredores Concesionados',
    NearbyTransportKind.conditional,
  ),
];

/// Máximo de transportes regulares permitidos cuando hay uno condicionado.
const int maxRegularWithConditional = 3;

const String nearbyTransportWarning =
    'Los siguientes transportes, al tener una gran cantidad de paradas, '
    'solamente se podrán elegire solo uno de ellos si y solo si no has '
    'elegido tres transportes de los que aparecen antes.';

/// Transportes regulares seleccionados por defecto (los 9 históricos).
final Set<String> defaultNearbyStationSystems = {
  for (final transport in nearbyStationTransports)
    if (!transport.isConditional) transport.name,
};

NearbyStationTransport? findNearbyStationTransport(String name) {
  for (final transport in nearbyStationTransports) {
    if (transport.name == name) return transport;
  }
  return null;
}

bool isConditionalNearbyTransport(String name) =>
    findNearbyStationTransport(name)?.isConditional ?? false;

int _countRegular(Iterable<String> systems) =>
    systems.where((name) => !isConditionalNearbyTransport(name)).length;

int _countConditional(Iterable<String> systems) =>
    systems.where(isConditionalNearbyTransport).length;

bool sameNearbyStationSystems(Set<String> a, Set<String> b) =>
    a.length == b.length && a.every(b.contains);

/// Aplica las reglas a una selección persistida o importada:
/// descarta nombres desconocidos, deja un solo condicionado y lo quita si hay
/// más de tres transportes regulares.
Set<String> normalizeNearbyStationSystems(Iterable<String> selected) {
  final result = <String>{
    for (final transport in nearbyStationTransports)
      if (selected.contains(transport.name)) transport.name,
  };

  if (_countConditional(result) > 1) {
    final firstConditional = nearbyStationTransports.firstWhere(
      (transport) => transport.isConditional && result.contains(transport.name),
    );
    result.removeWhere(
      (name) =>
          isConditionalNearbyTransport(name) && name != firstConditional.name,
    );
  }

  if (_countConditional(result) == 1 &&
      _countRegular(result) > maxRegularWithConditional) {
    result.removeWhere(isConditionalNearbyTransport);
  }

  return result;
}

/// Indica si la casilla de [name] puede cambiarse en el estado actual.
///
/// Una casilla ya marcada siempre se puede desmarcar; los condicionados solo
/// se pueden marcar si no hay otro condicionado y hay como máximo tres
/// transportes regulares.
bool canToggleNearbyStationSystem(Set<String> current, String name) {
  if (current.contains(name)) return true;

  final transport = findNearbyStationTransport(name);
  if (transport == null) return false;
  if (!transport.isConditional) return true;

  return _countConditional(current) == 0 &&
      _countRegular(current) <= maxRegularWithConditional;
}

/// Alterna [name] aplicando las reglas.
///
/// Si se marca un cuarto transporte regular mientras había uno condicionado,
/// el condicionado se desactiva para mantener la selección válida.
Set<String> toggleNearbyStationSystem(Set<String> current, String name) {
  if (!canToggleNearbyStationSystem(current, name)) return current;

  final next = <String>{...current};
  if (!next.remove(name)) {
    if (isConditionalNearbyTransport(name)) {
      next.removeWhere(isConditionalNearbyTransport);
    }
    next.add(name);
  }

  return normalizeNearbyStationSystems(next);
}
