import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Comprobación de conexión real. Se puede sustituir en pruebas con
/// [ConnectivityService.setInternetProbeForTesting].
typedef InternetProbe = Future<bool> Function();

class ConnectivityService {
  /// Indica si existe alguna interfaz de red activa (wifi, móvil, ethernet...).
  ///
  /// No garantiza que haya Internet: un portal cautivo o un router sin WAN
  /// también cuentan como "conectado".
  static final ValueNotifier<bool> isOnline = ValueNotifier<bool>(true);

  /// Indica si se pudo verificar una conexión a Internet real.
  static final ValueNotifier<bool> hasInternet = ValueNotifier<bool>(true);

  static final Connectivity _connectivity = Connectivity();
  static StreamSubscription<List<ConnectivityResult>>? _subscription;
  static Timer? _refreshTimer;
  static bool _initialized = false;
  static InternetProbe _probe = probeInternet;

  static const Duration _checkInterval = Duration(seconds: 60);
  static const Duration _probeTimeout = Duration(seconds: 3);

  static const List<String> _probeUrls = [
    'https://clients3.google.com/generate_204',
    'https://connectivitycheck.gstatic.com/generate_204',
  ];

  /// Consulta endpoints `generate_204`, que solo responden `204` vacío cuando
  /// hay salida real a Internet.
  ///
  /// Un portal cautivo devuelve `200` con HTML o falla TLS: se cuenta como sin
  /// conexión aunque [isOnline] sea `true`. Se prueban dos hosts para no
  /// depender de que uno esté bloqueado por la red.
  static Future<bool> probeInternet() async {
    final client = http.Client();
    try {
      final results = await Future.wait<bool>(
        _probeUrls.map((url) async {
          try {
            final uri = Uri.parse(
              '$url?ts=${DateTime.now().microsecondsSinceEpoch}',
            );
            final response = await client.get(uri).timeout(_probeTimeout);
            return response.statusCode == 204 ||
                (response.statusCode == 200 && response.body.isEmpty);
          } catch (_) {
            return false;
          }
        }),
      );
      return results.any((ok) => ok);
    } finally {
      client.close();
    }
  }

  static bool _hasConnection(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return !results.every((result) => result == ConnectivityResult.none);
  }

  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    final results = await _connectivity.checkConnectivity();
    isOnline.value = _hasConnection(results);
    await refreshInternet();

    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      isOnline.value = _hasConnection(results);
      unawaited(refreshInternet());
    });

    // Un cambio de interfaz no avisa cuando Internet cae (portal cautivo, VPN
    // caída, router sin WAN), así que se refresca también de forma periódica.
    _refreshTimer = Timer.periodic(_checkInterval, (_) {
      unawaited(refreshInternet());
    });
  }

  /// Vuelve a comprobar Internet y actualiza [hasInternet].
  ///
  /// Se expone para que una acción de red pueda refrescar el estado antes de
  /// ejecutarse y no quede bloqueada por un valor obsoleto.
  static Future<bool> refreshInternet() async {
    if (!isOnline.value) {
      hasInternet.value = false;
      return false;
    }
    final result = await _probe();
    hasInternet.value = result;
    return result;
  }

  @visibleForTesting
  static void setInternetProbeForTesting(InternetProbe probe) => _probe = probe;

  @visibleForTesting
  static void resetForTesting() {
    _probe = probeInternet;
  }

  static Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    isOnline.value = true;
    hasInternet.value = true;
    _initialized = false;
  }
}
