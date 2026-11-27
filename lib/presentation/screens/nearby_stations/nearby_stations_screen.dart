import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/nearby_station.dart';
import 'package:anuncia_mi_llegada/data/repositories/stations_repository.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/layouts/nearby_stations_screen_layout.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/shared/shared_buttons/custom_button.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:anuncia_mi_llegada/utils/nearby_station_actions.dart';
import 'package:anuncia_mi_llegada/utils/send_message_helper.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

/// Muestra las estaciones más cercanas al usuario, de menor a mayor distancia.
/// Cada estación tiene un botón para enviar el mensaje y otro para abrir Maps.
class NearbyStationsScreen extends StatefulWidget {
  static const name = 'nearby_stations_screen';

  const NearbyStationsScreen({super.key});

  @override
  State<NearbyStationsScreen> createState() => _NearbyStationsScreenState();
}

class _NearbyStationsScreenState extends State<NearbyStationsScreen> {
  static const double _maxMeters = 1000;
  static const int _limit = 20;

  bool _loading = true;
  String? _error;
  List<NearbyStation> _stations = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _fail('El servicio de ubicacion esta desactivado');
      return;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      _fail('No se pudo acceder a tu ubicación');
      return;
    }

    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      position = null;
    }
    if (position == null) {
      _fail('No se pudo obtener tu ubicacion actual');
      return;
    }

    final allowedSystems = PreferencesService.nearbyStationSystems.value;
    if (allowedSystems.isEmpty) {
      _fail(
        'Elige transportes en "Detectar estación cercana" para ver estaciones.',
      );
      return;
    }

    final stations = await StationsRepository.nearbyStationsWithin(
      latitude: position.latitude,
      longitude: position.longitude,
      maxMeters: _maxMeters,
      limit: _limit,
      allowedSystems: allowedSystems,
    );

    if (!mounted) return;
    setState(() {
      _stations = stations;
      _loading = false;
    });
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _loading = false;
    });
  }

  Future<void> _sendMessage(NearbyStation item) async {
    final result = await NearbyStationActions.sendMessage(item.station);
    if (result == SendMessageResult.success || !mounted) return;
    await SendMessageHelper.showSendMessageError(context, result);
  }

  Future<void> _openMaps(NearbyStation item) async {
    final opened = await NearbyStationActions.openInMaps(item.station);
    if (!opened && mounted) {
      NearbyStationActions.showMapsError(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ValueListenableBuilder<ThemeMode>(
        valueListenable: PreferencesService.isTrueDarkMode,
        builder: (context, themeMode, _) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            decoration: BoxDecoration(
              color: isDark ? null : AppTheme.backgroundColorLM,
              gradient: isDark ? AppTheme.backgroundColorDM : null,
            ),
            child: NearbyStationsScreenLayout(nearbyStationsView: _buildView()),
          );
        },
      ),
    );
  }

  Widget _buildView() {
    if (_loading) {
      return const Center(
        key: ValueKey('nearby_stations_loading'),
        child: CircularProgressIndicator(),
      );
    }

    if (_error != null) {
      return Center(
        key: const ValueKey('nearby_stations_error'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            CustomButton(
              buttonAction: _load,
              textOfButton: Text(
                'Reintentar',
                style: AppTheme.nunitoFamilyCustomButton.copyWith(fontSize: 15),
              ),
            ),
          ],
        ),
      );
    }

    if (_stations.isEmpty) {
      return const Center(
        key: ValueKey('nearby_stations_empty'),
        child: Text('No hay estaciones a menos de 1 km.'),
      );
    }

    return NearbyStationsList(
      stations: _stations,
      onSend: _sendMessage,
      onDirections: _openMaps,
    );
  }
}
