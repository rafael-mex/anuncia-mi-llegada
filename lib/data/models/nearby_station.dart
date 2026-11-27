import 'package:anuncia_mi_llegada/data/models/station_point.dart';

/// Estación cercana junto con la distancia a la que está del usuario.
class NearbyStation {
  const NearbyStation({required this.station, required this.distanceMeters});

  final StationPoint station;
  final double distanceMeters;
}
