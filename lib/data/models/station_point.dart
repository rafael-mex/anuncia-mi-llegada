class StationPoint {
  final String name;

  /// Nombre alternativo sin el nombre de la institución (columna `name_sig`).
  ///
  /// Se usa cuando el usuario decide no mostrar nombres de instituciones.
  final String? nameSig;
  final String system; 
  final String? line;
  final double latitude;
  final double longitude;

  const StationPoint ({
    required this.name,
    this.nameSig,
    required this.system, 
    this.line, 
    required this.latitude, 
    required this.longitude
  });

  /// Copia de esta estación con el nombre que corresponde a la preferencia
  /// [showInstitutionsName]: el nombre completo o su variante sin institución.
  StationPoint withDisplayName(bool showInstitutionsName) {
    if (showInstitutionsName) return this;
    final sig = nameSig;
    if (sig == null || sig.isEmpty || sig == name) return this;
    return StationPoint(
      name: sig,
      nameSig: nameSig,
      system: system,
      line: line,
      latitude: latitude,
      longitude: longitude,
    );
  }

  factory StationPoint.fromGeoJsonFeature(Map<String, dynamic> feature) {
    final properties = 
      feature['properties'] as Map<String, dynamic>? ?? const {};
    final geometry = feature['geometry'] as Map<String , dynamic>? ?? const {};
    final coordinates = geometry['coordinates'] as List? ?? const [];

  return StationPoint(
      name: (properties['NOMBRE'] as String?) ?? '',
      system: (properties['SISTEMA'] as String?) ?? '',
      line: properties['LINEA'] as String?,
      latitude: coordinates.isNotEmpty
          ? (coordinates[1] as num).toDouble()
          : 0,
      longitude: coordinates.isNotEmpty
          ? (coordinates[0] as num).toDouble()
          : 0,
    );
  }
}
