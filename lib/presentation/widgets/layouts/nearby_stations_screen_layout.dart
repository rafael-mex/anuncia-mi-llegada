import 'package:anuncia_mi_llegada/config/connectivity/connectivity_service.dart';
import 'package:anuncia_mi_llegada/data/models/nearby_station.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/shared/shared_buttons/wifi_off_button.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:flutter/material.dart';

class NearbyStationsScreenLayout extends StatelessWidget {
  final Widget nearbyStationsView;

  const NearbyStationsScreenLayout({
    required this.nearbyStationsView,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 15.0),
                child: ValueListenableBuilder<bool>(
                  valueListenable: ConnectivityService.isOnline,
                  builder: (context, isOnline, _) {
                    if (isOnline) return const SizedBox.shrink();
                    return const Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: EdgeInsets.only(right: 38, top: 45),
                        child: WifiOffButton(
                          textContent: "Revisa el estado de tu conexión.",
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          Text(
            'ESTACIONES CERCANAS',
            textAlign: TextAlign.center,
            style: AppTheme.metroStyle.copyWith(
              fontSize: 18,
              color: isDark ? const Color(0xFFBD7E52) : const Color(0xFFF69346),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(child: nearbyStationsView),
          const SizedBox(height: 50),
        ],
      ),
    );
  }
}

/// Lista reutilizable de estaciones ordenadas por proximidad.
class NearbyStationsList extends StatelessWidget {
  const NearbyStationsList({
    required this.stations,
    required this.onSend,
    required this.onDirections,
    this.scrollController,
    super.key,
  });

  final List<NearbyStation> stations;
  final ValueChanged<NearbyStation> onSend;
  final ValueChanged<NearbyStation> onDirections;
  final ScrollController? scrollController;

  static String formatDistance(double meters) => '${meters.round()} m';

  static String subtitleOf(NearbyStation item) {
    final station = item.station;
    final line = station.line?.trim() ?? '';
    final transport = line.isEmpty
        ? station.system
        : '${station.system} - $line';
    return '${formatDistance(item.distanceMeters)} · $transport';
  }

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const ValueKey('nearby_stations_list'),
      controller: scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: stations.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = stations[index];
        return ListTile(
          key: ValueKey('nearby_station_$index'),
          title: Text(item.station.name),
          subtitle: Text(subtitleOf(item)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: ValueKey('nearby_station_send_$index'),
                icon: const Icon(Icons.send_outlined),
                tooltip: 'Enviar mensaje',
                onPressed: () => onSend(item),
              ),
              IconButton(
                key: ValueKey('nearby_station_directions_$index'),
                icon: const Icon(Icons.directions_outlined),
                tooltip: 'Abrir en Google Maps',
                onPressed: () => onDirections(item),
              ),
            ],
          ),
        );
      },
    );
  }
}
