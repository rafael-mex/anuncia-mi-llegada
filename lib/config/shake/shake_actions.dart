import 'dart:async';

import 'package:anuncia_mi_llegada/config/connectivity/connectivity_service.dart';
import 'package:anuncia_mi_llegada/config/mapbox_geocoding.dart';
import 'package:anuncia_mi_llegada/config/menu/custom_location_items.dart';
import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/config/router/app_router.dart';
import 'package:anuncia_mi_llegada/config/shake/shake_action.dart';
import 'package:anuncia_mi_llegada/data/models/history_items.dart';
import 'package:anuncia_mi_llegada/data/models/nearby_station.dart';
import 'package:anuncia_mi_llegada/data/repositories/stations_repository.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/layouts/nearby_stations_screen_layout.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:anuncia_mi_llegada/utils/nearby_station_actions.dart';
import 'package:anuncia_mi_llegada/utils/platform_dialog_helper.dart';
import 'package:anuncia_mi_llegada/utils/resend_message_helper.dart';
import 'package:anuncia_mi_llegada/utils/send_message_helper.dart';
import 'package:anuncia_mi_llegada/utils/sos_message_helper.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';

/// Acciones que el selector registra para que la sacudida pueda manejarlas.
class ShakeSelectorHandlers {
  const ShakeSelectorHandlers({
    required this.canGoBack,
    required this.onBack,
    required this.canReset,
    required this.onReset,
    required this.canReverse,
    required this.onReverse,
  });

  final bool Function() canGoBack;
  final VoidCallback onBack;
  final bool Function() canReset;
  final VoidCallback onReset;
  final bool Function() canReverse;
  final Future<void> Function() onReverse;
}

/// Despacha la única sacudida que reconoce el paquete `shake_gesture` a la
/// acción elegida por el usuario en Ajustes.
class ShakeActions {
  static const Duration debounce = Duration(seconds: 2);

  /// Inyectable en tests para verificar el debounce sin esperar.
  static DateTime Function() now = DateTime.now;

  static DateTime? _lastShake;
  static ShakeSelectorHandlers? _selectorHandlers;

  /// Evita que varias sacudidas abran hojas encimadas mientras una ya está
  /// abierta o todavía se está cargando la ubicación.
  static bool _isSheetOpen = false;

  static void registerSelectorHandlers(ShakeSelectorHandlers handlers) {
    _selectorHandlers = handlers;
  }

  static void unregisterSelectorHandlers() {
    _selectorHandlers = null;
  }

  @visibleForTesting
  static void resetForTesting() {
    _lastShake = null;
    _selectorHandlers = null;
    _isSheetOpen = false;
  }

  static void onShake() {
    final current = now();
    if (_lastShake != null && current.difference(_lastShake!) < debounce) {
      return;
    }
    _lastShake = current;

    final action = ShakeAction.fromKey(PreferencesService.shakeAction.value);
    if (action == ShakeAction.none) return;

    switch (action) {
      case ShakeAction.none:
        return;
      case ShakeAction.nearbyStations:
        final context = rootNavigatorKey.currentContext;
        if (context != null) unawaited(_openNearbyStationsSheet(context));
      case ShakeAction.currentLocation:
        final context = rootNavigatorKey.currentContext;
        if (context != null) _useCurrentLocation(context);
      case ShakeAction.sos:
        final context = rootNavigatorKey.currentContext;
        if (context != null) unawaited(_sendSos(context));
      case ShakeAction.selectorBack:
        _selectorAction(
          canRun: _selectorHandlers?.canGoBack ?? (() => false),
          run: () => _selectorHandlers!.onBack(),
          message: 'Retroceder solo está disponible en el selector.',
        );
      case ShakeAction.selectorReset:
        _selectorAction(
          canRun: _selectorHandlers?.canReset ?? (() => false),
          run: () => _selectorHandlers!.onReset(),
          message: 'Reiniciar solo está disponible en el selector.',
        );
      case ShakeAction.selectorReverse:
        _selectorAction(
          canRun: _selectorHandlers?.canReverse ?? (() => false),
          run: () => unawaited(_selectorHandlers!.onReverse()),
          message:
              'Voltear la dirección solo está disponible al elegir estación.',
        );
      case ShakeAction.toggleTheme:
        _toggleTheme();
      case ShakeAction.resendLast:
        final context = rootNavigatorKey.currentContext;
        if (context != null) _resendLast(context);
    }
  }

  static void _selectorAction({
    required bool Function() canRun,
    required VoidCallback run,
    required String message,
  }) {
    if (!canRun()) {
      _showMessage(message);
      return;
    }
    run();
  }

  /// Abre la hoja de estaciones cercanas. La bandera se mantiene activa también
  /// mientras se espera la ubicación, de modo que una segunda sacudida no pueda
  /// apilar otra hoja encima.
  static Future<void> _openNearbyStationsSheet(BuildContext context) async {
    if (_isSheetOpen) return;
    _isSheetOpen = true;
    try {
      final loaded = await _loadNearbyStationsForSheet();
      if (!context.mounted) return;

      if (loaded.error != null) {
        await showPlatformMessage(
          context: context,
          title: 'No se pudieron cargar las estaciones',
          message: loaded.error!,
        );
        return;
      }

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        enableDrag: true,
        isDismissible: true,
        barrierColor: Colors.black54,
        backgroundColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (sheetContext) {
          return DraggableScrollableSheet(
            initialChildSize: 0.45,
            minChildSize: 0.25,
            maxChildSize: 0.75,
            expand: false,
            builder: (context, scrollController) {
              return ValueListenableBuilder<ThemeMode>(
                valueListenable: PreferencesService.isTrueDarkMode,
                builder: (context, value, child) {
                  final isDark =
                      Theme.of(context).brightness == Brightness.dark;
                  return Container(
                    decoration: BoxDecoration(
                      color: isDark ? null : AppTheme.backgroundColorLM,
                      gradient: isDark ? AppTheme.backgroundColorDM : null,
                    ),
                    child: NearbyStationsScreenLayout(
                      nearbyStationsView: loaded.stations.isEmpty
                          ? const Center(
                              key: ValueKey('nearby_stations_empty'),
                              child: Text('No hay estaciones a menos de 1 km.'),
                            )
                          : NearbyStationsList(
                              stations: loaded.stations,
                              scrollController: scrollController,
                              onSend: (item) async {
                                Navigator.of(sheetContext).pop();
                                final result =
                                    await NearbyStationActions.sendMessage(
                                      item.station,
                                    );
                                if (result == SendMessageResult.success) return;
                                final rootContext =
                                    rootNavigatorKey.currentContext;
                                if (rootContext != null &&
                                    rootContext.mounted) {
                                  await SendMessageHelper.showSendMessageError(
                                    rootContext,
                                    result,
                                  );
                                }
                              },
                              onDirections: (item) async {
                                Navigator.of(sheetContext).pop();
                                final opened =
                                    await NearbyStationActions.openInMaps(
                                      item.station,
                                    );
                                if (opened) return;
                                final rootContext =
                                    rootNavigatorKey.currentContext;
                                if (rootContext != null &&
                                    rootContext.mounted) {
                                  NearbyStationActions.showMapsError(
                                    rootContext,
                                  );
                                }
                              },
                            ),
                    ),
                  );
                },
              );
            },
          );
        },
      );
    } finally {
      _isSheetOpen = false;
    }
  }

  static Future<({List<NearbyStation> stations, String? error})>
  _loadNearbyStationsForSheet() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return (
        stations: const <NearbyStation>[],
        error: 'El servicio de ubicacion esta desactivado',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return (
        stations: const <NearbyStation>[],
        error: 'No se pudo acceder a tu ubicación',
      );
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
      return (
        stations: const <NearbyStation>[],
        error: 'No se pudo obtener tu ubicacion actual',
      );
    }

    final allowed = PreferencesService.nearbyStationSystems.value;
    if (allowed.isEmpty) {
      return (
        stations: const <NearbyStation>[],
        error:
            'Elige transportes en "Detectar estación cercana" para ver estaciones.',
      );
    }

    final stations = await StationsRepository.nearbyStationsWithin(
      latitude: position.latitude,
      longitude: position.longitude,
      maxMeters: 1000,
      limit: 20,
      allowedSystems: allowed,
    );
    return (stations: stations, error: null as String?);
  }

  static void _useCurrentLocation(BuildContext context) {
    if (!ConnectivityService.hasInternet.value &&
        !PreferencesService.nearbyDetectionEnabled) {
      _showMessage(offlineStationErrorMessage());
      return;
    }
    unawaited(getCurrentLocationAndSend(context));
  }

  static void _toggleTheme() {
    final current = PreferencesService.isTrueDarkMode.value;
    PreferencesService.isTrueDarkMode.value = current == ThemeMode.dark
        ? ThemeMode.light
        : ThemeMode.dark;
  }

  static void _resendLast(BuildContext context) {
    final records = PreferencesService.historyList.value;
    if (records.isEmpty) {
      _showMessage('Aún no hay mensajes enviados para reenviar.');
      return;
    }
    unawaited(_resend(context, records.first));
  }

  static Future<void> _resend(BuildContext context, HistoryItems record) async {
    final result = await resendHistoryMessage(record);
    if (result == SendMessageResult.success || !context.mounted) return;
    await SendMessageHelper.showSendMessageError(context, result);
  }

  static Future<void> _sendSos(BuildContext context) async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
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
      if (context.mounted) {
        await showPlatformMessage(
          context: context,
          title: 'Sin acceso a la ubicación',
          message:
              'No se pudo acceder a tu ubicación. Revisa los permisos de la app.',
        );
      }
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

    final allowed = PreferencesService.nearbyStationSystems.value;
    final station = allowed.isEmpty
        ? null
        : await StationsRepository.nearestStationWithin(
            latitude: position.latitude,
            longitude: position.longitude,
            maxMeters: StationsRepository.nearbyStationMaxMeters,
            allowedSystems: allowed,
          );

    String? address;
    if (ConnectivityService.hasInternet.value) {
      address = await reverseGeocode(position.latitude, position.longitude);
    }

    final message = buildSosMessage(
      stationName: station?.name,
      transportName: station?.system,
      lineName: station?.line,
      address: address,
      latitude: position.latitude,
      longitude: position.longitude,
    );

    if (!context.mounted) return;
    final confirmed = await _confirmSos(context, message);
    if (!confirmed || !context.mounted) return;

    // El SOS siempre se comparte, aunque el usuario prefiera SMS o WhatsApp.
    try {
      await SharePlus.instance.share(ShareParams(text: message));
      await PreferencesService.saveToHistoryItems(
        HistoryItems(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          stationName: message,
          transportAndLineName: 'Mensaje SOS',
          category: 'SOS',
          messageTime: DateTime.now(),
        ),
      );
    } catch (_) {
      if (context.mounted) {
        await showPlatformMessage(
          context: context,
          title: 'No se pudo compartir el SOS',
          message: 'No se pudo compartir el mensaje SOS. Inténtalo de nuevo.',
        );
      }
    }
  }

  static Future<bool> _confirmSos(BuildContext context, String message) async {
    final completer = Completer<bool>();
    showPlatformDialog(
      context: context,
      title: '¿Enviar mensaje SOS?',
      content: message,
      barrierDismissible: false,
      actions: [
        PlatformDialogAction(
          text: 'Cancelar',
          isCancel: true,
          onPressed: () => completer.complete(false),
        ),
        PlatformDialogAction(
          text: 'Enviar SOS',
          onPressed: () => completer.complete(true),
        ),
      ],
    );
    return completer.future;
  }

  static void _showMessage(String text) {
    final context = rootNavigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    showPlatformMessage(context: context, message: text);
  }
}
