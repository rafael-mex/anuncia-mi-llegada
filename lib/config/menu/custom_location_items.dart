import 'dart:async';
import 'package:anuncia_mi_llegada/config/connectivity/connectivity_service.dart';
import 'package:anuncia_mi_llegada/config/mapbox_geocoding.dart';
import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/history_items.dart';
import 'package:anuncia_mi_llegada/data/repositories/stations_repository.dart';
import 'package:anuncia_mi_llegada/presentation/screens/selectors/custom_location/map_screen.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/dialogs/gps_loading_dialog.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:anuncia_mi_llegada/utils/platform_dialog_helper.dart';
import 'package:anuncia_mi_llegada/utils/send_message_helper.dart';
import 'package:anuncia_mi_llegada/utils/station_message_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Qué necesita una opción para poder ejecutarse.
enum NetworkRequirement {
  /// No necesita red (por ejemplo, la ubicación manual).
  none,

  /// Necesita Internet real: mapa y buscador.
  online,

  /// Funciona sin Internet si se detectó una estación cercana en local.
  onlineOrNearbyStation,
}

class MenuItem {
  final Widget title;
  final Widget icon;
  final Widget widget;
  final Future<void> Function(BuildContext context)? onTap;
  final NetworkRequirement networkRequirement;

  MenuItem({
    required this.title,
    required this.icon,
    required this.widget,
    this.onTap,
    this.networkRequirement = NetworkRequirement.none,
  });
}

/// Indica si una opción debe desactivarse por falta de conexión.
bool isCustomLocationItemDisabled(
  MenuItem item, {
  required bool hasInternet,
  required bool nearbyDetectionEnabled,
}) {
  switch (item.networkRequirement) {
    case NetworkRequirement.none:
      return false;
    case NetworkRequirement.online:
      return !hasInternet;
    case NetworkRequirement.onlineOrNearbyStation:
      return !hasInternet && !nearbyDetectionEnabled;
  }
}

final appCustomLocationItems = <MenuItem>[
  MenuItem(
    title: Column(
      children: [
        const SizedBox(height: 40),
        Text(
          "UBICACIÓN \nMANUAL",
          style: AppTheme.metroStyle.copyWith(fontSize: 21),
        ),
      ],
    ),
    icon: SvgPicture.asset(
      'assets/icons/custom_location_icons/ubicacion_manual.svg',
    ),
    widget: ManualLocationText(),
  ),
  MenuItem(
    title: Text("UBICAR EN EL \nMAPA", style: AppTheme.metroStyle),
    icon: SvgPicture.asset(
      'assets/icons/custom_location_icons/uso_del_mapa.svg',
    ),
    onTap: _openMapAndSend,
    widget: const SizedBox(height: 0),
    networkRequirement: NetworkRequirement.online,
  ),
  MenuItem(
    title: Text(
      "USAR UBICACIÓN ACTUAL",
      style: AppTheme.metroStyle.copyWith(fontSize: 21),
    ),
    icon: SvgPicture.asset(
      'assets/icons/custom_location_icons/ubicacion_actual.svg',
    ),
    onTap: getCurrentLocationAndSend,
    widget: const SizedBox(height: 0),
    networkRequirement: NetworkRequirement.onlineOrNearbyStation,
  ),
];

/// Arma el mensaje de una ubicación personalizada.
///
/// El transporte solo se incluye cuando [showTransportName] está activo y hay
/// un transporte detectado (la ubicación coincide con una estación); si no, el
/// mensaje se envía sin transporte porque no hay ninguno que mostrar.
@visibleForTesting
String buildCustomLocationMessage({
  required String messageBody,
  required String locationText,
  required bool showTransportName,
  String? transport,
}) {
  return buildStationMessage(
    messageBody: messageBody,
    stationName: locationText,
    showTransportName: showTransportName,
    transportName: transport,
  );
}

Future<void> _sendLocation(
  BuildContext context,
  String locationText,
  String type,
  String? transport,
) async {
  if (locationText.trim().isEmpty) return;

  final sendedMessage = buildCustomLocationMessage(
    messageBody: PreferencesService.messageBody.value,
    locationText: locationText,
    showTransportName: PreferencesService.willBeShowedTransportName.value,
    transport: transport,
  );

  final result = await SendMessageHelper.sendMessage(sendedMessage);

  if (result == SendMessageResult.success) {
    final newHistoryItem = HistoryItems(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      category: "UBI.PERSONALIZADA",
      stationName: locationText.trim(),
      transportAndLineName: 'Tipo: $type',
      transportName: transport ?? '',
      messageTime: DateTime.now(),
    );
    await PreferencesService.saveToHistoryItems(newHistoryItem);
    return;
  }

  if (context.mounted) {
    await SendMessageHelper.showSendMessageError(context, result);
  }
}

/// Intentos y espera entre reintentos al resolver una dirección por red.
const int _reverseGeocodeAttempts = 3;
const Duration _reverseGeocodeRetryDelay = Duration(milliseconds: 600);

const String _addressErrorMessage =
    'No se pudo obtener la dirección. Revisa tu conexión e inténtalo de nuevo.';

/// Explica por qué no se pudo anunciar la ubicación sin Internet.
String offlineStationErrorMessage() {
  if (PreferencesService.nearbyDetectionEnabled) {
    return 'Sin conexión solo podemos anunciar estaciones cercanas y no estás '
        'cerca de ninguna. Escribe la ubicación manualmente.';
  }
  return 'Sin conexión solo podemos anunciar estaciones cercanas. Elige '
      'transportes en "Detectar estación cercana" o escribe la ubicación '
      'manualmente.';
}

/// Resuelve la dirección de [lat]/[lng] reintentando ante fallos de red.
///
/// Devuelve `null` si tras todos los intentos no se obtuvo una dirección.
Future<String?> _reverseGeocodeWithRetry(double lat, double lng) async {
  for (var attempt = 0; attempt < _reverseGeocodeAttempts; attempt++) {
    final address = await reverseGeocode(lat, lng);
    if (address != null && address.isNotEmpty) return address;
    if (attempt < _reverseGeocodeAttempts - 1) {
      await Future<void>.delayed(_reverseGeocodeRetryDelay);
    }
  }
  return null;
}

/// Texto, tipo y transporte de una ubicación.
///
/// [location] es `null` cuando no se pudo obtener una dirección: en ese caso
/// nunca se usan las coordenadas crudas. [transport] solo viene cuando la
/// ubicación coincide con una estación detectada.
Future<(String? location, String type, String? transport)>
_resolveLocationText({
  required double lat,
  required double lng,
  required String defaultType,
  bool allowNetworkLookup = true,
}) async {
  final selectedSystems = PreferencesService.nearbyStationSystems.value;
  if (selectedSystems.isNotEmpty) {
    final nearest = await StationsRepository.nearestStationWithin(
      latitude: lat,
      longitude: lng,
      maxMeters: StationsRepository.nearbyStationMaxMeters,
      allowedSystems: selectedSystems,
    );
    if (nearest != null && nearest.name.trim().isNotEmpty) {
      return (nearest.name, 'Estacion cercana', nearest.system);
    }
  }

  // Sin Internet no se intenta la geocodificación: evitaría esperar los 3
  // reintentos de 8 s para acabar mostrando un error genérico.
  if (!allowNetworkLookup) return (null, defaultType, null);

  final address = await _reverseGeocodeWithRetry(lat, lng);
  if (address == null || address.isEmpty) {
    return (null, defaultType, null);
  }
  return (address, defaultType, null);
}

void _showAddressError(
  BuildContext context, {
  String message = _addressErrorMessage,
}) {
  if (!context.mounted) return;
  showPlatformMessage(
    context: context,
    title: 'No se pudo obtener la dirección',
    message: message,
  );
}

Future<void> _openMapAndSend(BuildContext context) async {
  final selectedPoint = await Navigator.of(
    context,
  ).push<LatLng>(MaterialPageRoute(builder: (_) => const MapScreen()));
  if (selectedPoint == null) return;

  final (location, type, transport) = await _resolveLocationText(
    lat: selectedPoint.latitude,
    lng: selectedPoint.longitude,
    defaultType: 'Buscada en el mapa',
  );

  if (location == null) {
    if (context.mounted) _showAddressError(context);
    return;
  }
  if (!context.mounted) return;

  await _sendLocation(context, location, type, transport);
}

Future<void> getCurrentLocationAndSend(BuildContext context) async {
  final cancelled = ValueNotifier<bool>(false);
  var dialogVisible = false;

  // Cierra el diálogo de carga una sola vez y solo si sigue abierto.
  void closeDialog() {
    if (!dialogVisible) return;
    dialogVisible = false;
    // Si el usuario canceló, el propio botón ya cerró el diálogo.
    if (cancelled.value) return;
    if (context.mounted) Navigator.of(context).pop();
  }

  try {
    final isServiceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!isServiceEnabled) {
      if (context.mounted) {
        await showPlatformMessage(
          context: context,
          title: 'Ubicación desactivada',
          message: 'El servicio de ubicación está desactivado.',
        );
      }
      return;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return;
    }
    if (!context.mounted) return;

    unawaited(showGpsLoadingDialog(context, cancelled: cancelled));
    dialogVisible = true;
    // Deja que el diálogo se pinte antes de empezar a trabajar.
    await WidgetsBinding.instance.endOfFrame;

    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (e) {
      position = null;
    }

    if (cancelled.value) return;

    if (position == null) {
      closeDialog();
      if (context.mounted) {
        await showPlatformMessage(
          context: context,
          title: 'No se pudo obtener tu ubicación',
          message:
              'No se pudo obtener tu ubicación actual. Inténtalo de nuevo.',
        );
      }
      return;
    }

    // El diálogo se mantiene hasta resolver la dirección, no solo hasta el GPS.
    final hasInternet = ConnectivityService.hasInternet.value;
    final (location, type, transport) = await _resolveLocationText(
      lat: position.latitude,
      lng: position.longitude,
      defaultType: 'Ubicacion actual',
      allowNetworkLookup: hasInternet,
    );

    if (cancelled.value) return;
    closeDialog();

    if (location == null) {
      if (context.mounted) {
        _showAddressError(
          context,
          message: hasInternet
              ? _addressErrorMessage
              : offlineStationErrorMessage(),
        );
      }
      return;
    }
    if (!context.mounted) return;

    await _sendLocation(context, location, type, transport);
  } catch (_) {
    closeDialog();
    if (context.mounted) {
      await showPlatformMessage(
        context: context,
        title: 'Error al obtener la ubicación',
        message:
            'Ocurrió un problema al obtener tu ubicación. Inténtalo de nuevo.',
      );
    }
  }
}

class ManualLocationText extends StatefulWidget {
  const ManualLocationText({super.key});

  @override
  State<ManualLocationText> createState() => _ManualLocationTextState();
}

class _ManualLocationTextState extends State<ManualLocationText> {
  final TextEditingController _manualUbicationController =
      TextEditingController();

  @override
  void dispose() {
    _manualUbicationController.dispose();
    super.dispose();
  }

  Future<void> _categorizingLocation(String locationText, String type) async {
    if (locationText.trim().isEmpty) return;
    // La ubicación manual no tiene transporte asociado.
    await _sendLocation(context, locationText, type, null);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: PreferencesService.messageBody,
      builder: (context, messageBody, _) {
        return SizedBox(
          height: 45,
          child: TextField(
            controller: _manualUbicationController,
            style: AppTheme.nunitoFamilySubtitle,
            textInputAction: TextInputAction.send,
            onSubmitted: (val) =>
                _categorizingLocation(val, 'Ubicacion manual'),
            decoration: InputDecoration(
              prefixText: '$messageBody ',
              prefixStyle: const TextStyle(
                fontFamily: 'Nunito',
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
              enabledBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFFF69346)),
              ),
              focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFFB6A3A3), width: 2),
              ),
              suffixIcon: IconButton(
                icon: const Icon(Icons.send_rounded, color: Color(0xFFB6A3A3)),
                onPressed: () => _categorizingLocation(
                  _manualUbicationController.text,
                  'Ubicacion manual',
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
