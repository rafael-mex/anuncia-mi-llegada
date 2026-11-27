import 'package:latlong2/latlong.dart';

import '../../config/preferences/preferences_service.dart';
import '../models/nearby_station.dart';
import '../models/nearby_station_transport.dart';
import '../models/station_point.dart';
import 'movilidad_db_repository.dart';

/// Estaciones con coordenadas para la detección de estación cercana.
class StationsRepository {
  static const double nearbyStationMaxMeters = 200;

  static const Distance _distance = Distance();

  static Future<List<StationPoint>> loadAllStations() {
    return MovilidadDbRepository.instance.loadAllStations();
  }

  /// Estación más cercana a [latitude]/[longitude] dentro de [maxMeters].
  ///
  /// Solo se consideran los sistemas de [allowedSystems] (por defecto, los
  /// transportes detectados históricamente). Devuelve la [StationPoint]
  /// completa (nombre y transporte) para poder anunciar el transporte cuando
  /// la ubicación coincide con una estación.
  static Future<StationPoint?> nearestStationWithin({
    required double latitude,
    required double longitude,
    required double maxMeters,
    Set<String>? allowedSystems,
  }) async {
    final stations = await loadAllStations();
    final allowed = allowedSystems ?? defaultNearbyStationSystems;
    final origin = LatLng(latitude, longitude);

    StationPoint? nearest;
    var minDistance = double.infinity;

    for (final station in stations) {
      if (!allowed.contains(station.system)) continue;
      final distance = _distance.as(
        LengthUnit.Meter,
        origin,
        LatLng(station.latitude, station.longitude),
      );
      if (distance < minDistance) {
        minDistance = distance;
        nearest = station;
      }
    }

    if (minDistance <= maxMeters && nearest != null) {
      // El nombre de la estación respeta la preferencia del usuario: si decidió
      // no mostrar instituciones, se anuncia la variante `name_sig`.
      return nearest.withDisplayName(
        PreferencesService.willBeShowedInstitutionsName.value,
      );
    }
    return null;
  }

  /// Estaciones dentro de [maxMeters], ordenadas de menor a mayor distancia.
  ///
  /// Solo se consideran los sistemas elegidos en Ajustes y se limita la lista
  /// para no llenar la pantalla con estaciones demasiado lejanas.
  static Future<List<NearbyStation>> nearbyStationsWithin({
    required double latitude,
    required double longitude,
    required double maxMeters,
    int limit = 20,
    Set<String>? allowedSystems,
  }) async {
    final stations = await loadAllStations();
    final allowed = allowedSystems ?? defaultNearbyStationSystems;
    final origin = LatLng(latitude, longitude);
    final showInstitutions =
        PreferencesService.willBeShowedInstitutionsName.value;

    final nearby = <NearbyStation>[];
    for (final station in stations) {
      if (!allowed.contains(station.system)) continue;
      final distance = _distance.as(
        LengthUnit.Meter,
        origin,
        LatLng(station.latitude, station.longitude),
      );
      if (distance <= maxMeters) {
        nearby.add(
          NearbyStation(
            station: station.withDisplayName(showInstitutions),
            distanceMeters: distance,
          ),
        );
      }
    }

    nearby.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
    return nearby.take(limit).toList();
  }

  /// Alias conservado para el código que usaba el nombre anterior.
  static Future<List<NearbyStation>> nearestStationsWithin({
    required double latitude,
    required double longitude,
    required double maxMeters,
    int limit = 20,
    Set<String>? allowedSystems,
  }) => nearbyStationsWithin(
    latitude: latitude,
    longitude: longitude,
    maxMeters: maxMeters,
    limit: limit,
    allowedSystems: allowedSystems,
  );
}
