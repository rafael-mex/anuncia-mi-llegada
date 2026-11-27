import 'package:flutter/material.dart';

/// Acción que ejecuta la app cuando el usuario sacude el celular.
///
/// El valor [key] es el que se persiste en `SharedPreferences`, por lo que
/// cambiar el texto visible no obliga a migrar la preferencia.
enum ShakeAction {
  none('none', 'Ninguna', Icons.block),
  nearbyStations(
    'nearby_stations',
    'Visualizar estaciones cercanas a mí',
    Icons.place_outlined,
  ),
  currentLocation(
    'current_location',
    'Usar mi ubicación actual',
    Icons.my_location,
  ),
  sos('sos', 'Mensaje SOS', Icons.warning_amber_rounded),
  selectorBack(
    'selector_back',
    'Retroceder un paso del selector',
    Icons.arrow_back_rounded,
  ),
  selectorReset('selector_reset', 'Reiniciar selector', Icons.restart_alt),
  selectorReverse(
    'selector_reverse',
    'Voltear dirección de las estaciones',
    Icons.swap_horiz,
  ),
  toggleTheme('toggle_theme', 'Alternar tema', Icons.brightness_4_outlined),
  resendLast('resend_last', 'Reenviar último mensaje', Icons.send_outlined);

  const ShakeAction(this.key, this.label, this.icon);

  final String key;
  final String label;
  final IconData icon;

  /// Normaliza un valor guardado; cualquier clave desconocida desactiva el
  /// gesto en lugar de ejecutar una acción inesperada.
  static ShakeAction fromKey(String? key) {
    for (final action in ShakeAction.values) {
      if (action.key == key) return action;
    }
    return ShakeAction.none;
  }
}
