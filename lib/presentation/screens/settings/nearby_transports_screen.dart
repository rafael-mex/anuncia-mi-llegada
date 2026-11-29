import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/nearby_station_transport.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/layouts/nearby_transports_screen_layout.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/shared/shared_buttons/custom_button.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:anuncia_mi_llegada/utils/platform_dialog_helper.dart';
import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:flutter/material.dart';

/// Permite elegir qué transportes se tienen en cuenta al detectar una
/// estación cercana antes de anunciar la ubicación actual.
class NearbyTransportsScreen extends StatelessWidget {
  static const name = 'nearby_transports_screen';

  const NearbyTransportsScreen({super.key});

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
            // -------------------------------------
            child: NearbyTransportsScreenLayout(
              nearbyTransportsView: const _TransportsList(),
            ),
          );
        },
      ),
    );
  }
}

class _TransportsList extends StatelessWidget {
  const _TransportsList();

  void _toggle(BuildContext context, String name, Set<String> current) {
    final next = toggleNearbyStationSystem(current, name);

    final removedConditionals = current
        .where(isConditionalNearbyTransport)
        .where((system) => !next.contains(system));

    PreferencesService.setNearbyStationSystems(next);

    // El usuario marcó un cuarto transporte normal: la regla quitó el
    // condicionado que había, así que se lo avisamos.
    if (!isConditionalNearbyTransport(name) &&
        removedConditionals.isNotEmpty &&
        context.mounted) {
      showPlatformMessage(
        context: context,
        title: 'Transporte desactivado',
        message:
            'Se desactivó ${removedConditionals.join(', ')} porque seleccionaste '
            'más de $maxRegularWithConditional transportes.',
      );
    }
  }

  /// Selecciona todos los transportes normales (los 9 históricos). Si había
  /// uno condicionado marcado, la normalización lo quita porque ya hay más de
  /// tres transportes regulares.
  void _selectAll() {
    PreferencesService.setNearbyStationSystems(defaultNearbyStationSystems);
  }

  void _clearAll() {
    PreferencesService.setNearbyStationSystems(const <String>{});
  }

  bool _isDark(BuildContext context) {
    final mode = isTrueDarkMode.value;
    if (mode == ThemeMode.dark) return true;
    if (mode == ThemeMode.light) return false;
    return Theme.of(context).brightness == Brightness.dark;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: PreferencesService.nearbyStationSystems,
      builder: (context, selected, _) {
        final color = Theme.of(context).textTheme.bodyMedium?.color;
        final titleStyle = AppTheme.nunitoFamily.copyWith(color: color);
        final subtitleStyle = AppTheme.nunitoFamilySubtitle.copyWith(
          color: color,
        );

        return ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            Text(
              'Elige los transportes que la app debe revisar al detectar tu '
              'ubicación actual.',
              style: subtitleStyle,
            ),
            const SizedBox(height: 12),
            Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CustomButton(
                    key: const ValueKey('select_all_nearby_transports'),
                    forcedColor: _isDark(context)
                        ? const Color.fromARGB(255, 33, 16, 3)
                        : Color(0xFFF69346),
                    buttonAction: _selectAll,
                    textOfButton: Text(
                      'Seleccionar todo',
                      style: AppTheme.nunitoFamilyCustomButton.copyWith(
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  CustomButton(
                    key: const ValueKey('clear_all_nearby_transports'),
                    buttonAction: _clearAll,
                    forcedColor: _isDark(context)
                        ? const Color.fromARGB(255, 33, 16, 3)
                        : Color(0xFFF69346),
                    textOfButton: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Text(
                        'Deseleccionar todo',
                        textAlign: TextAlign.center,
                        style: AppTheme.nunitoFamilyCustomButton.copyWith(
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final transport in nearbyStationTransports.where(
              (transport) => !transport.isConditional,
            ))
              _TransportCheckbox(
                key: ValueKey('nearby_checkbox_${transport.name}'),
                name: transport.name,
                checked: selected.contains(transport.name),
                enabled: true,
                titleStyle: titleStyle,
                subtitleStyle: subtitleStyle,
                onToggle: () => _toggle(context, transport.name, selected),
              ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color?.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: color?.withValues(alpha: 0.2) ?? Colors.grey,
                ),
              ),
              child: Text(nearbyTransportWarning, style: subtitleStyle),
            ),
            const SizedBox(height: 12),
            for (final transport in nearbyStationTransports.where(
              (transport) => transport.isConditional,
            ))
              _TransportCheckbox(
                key: ValueKey('nearby_checkbox_${transport.name}'),
                name: transport.name,
                checked: selected.contains(transport.name),
                enabled: canToggleNearbyStationSystem(selected, transport.name),
                titleStyle: titleStyle,
                subtitleStyle: subtitleStyle,
                onToggle: () => _toggle(context, transport.name, selected),
              ),
          ],
        );
      },
    );
  }
}

class _TransportCheckbox extends StatelessWidget {
  const _TransportCheckbox({
    super.key,
    required this.name,
    required this.checked,
    required this.enabled,
    required this.titleStyle,
    required this.subtitleStyle,
    required this.onToggle,
  });

  final String name;
  final bool checked;
  final bool enabled;
  final TextStyle titleStyle;
  final TextStyle subtitleStyle;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.5,
      // El fondo animado de la pantalla no debe ocultar el ink del ListTile.
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: AdaptiveCheckbox(
            key: ValueKey('checkbox_$name'),
            value: checked,
            activeColor: const Color(0xFFF26400),
            onChanged: enabled ? (_) => onToggle() : null,
          ),
          title: Text(name, style: titleStyle),
          subtitle: enabled
              ? null
              : Text(
                  checked
                      ? 'Desactívalo para elegir otro.'
                      : 'Máximo un transporte de este grupo y hasta '
                            '$maxRegularWithConditional de los anteriores.',
                  style: subtitleStyle,
                ),
          onTap: enabled ? onToggle : null,
        ),
      ),
    );
  }
}
