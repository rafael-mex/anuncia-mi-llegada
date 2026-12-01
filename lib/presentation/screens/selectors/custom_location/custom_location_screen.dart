import 'package:anuncia_mi_llegada/config/connectivity/connectivity_service.dart';
import 'package:anuncia_mi_llegada/config/menu/custom_location_items.dart';
import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/layouts/custom_location_screen_layout.dart';
import 'package:anuncia_mi_llegada/utils/implement_background.dart';
import 'package:flutter/material.dart';

class CustomLocationScreen extends StatelessWidget {
  static const name = 'custom_location_screen';

  const CustomLocationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          //Implementación del backgroundColor
          ImplementBackground(),
          //----------------------------------
          CustomLocationScreenLayout(
            customLocationOptions: Center(
              child: const _CustomLocationItemsView(),
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomLocationItemsView extends StatelessWidget {
  const _CustomLocationItemsView();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: appCustomLocationItems.length,
      itemBuilder: (BuildContext context, int index) {
        final menuItem = appCustomLocationItems[index];

        return _CustomListTitle(menuItem: menuItem);
      },
    );
  }
}

class _CustomListTitle extends StatelessWidget {
  const _CustomListTitle({required this.menuItem});

  final MenuItem menuItem;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ConnectivityService.hasInternet,
      builder: (context, hasInternet, _) {
        return ValueListenableBuilder<Set<String>>(
          valueListenable: PreferencesService.nearbyStationSystems,
          builder: (context, selectedSystems, _) {
            final disabled = isCustomLocationItemDisabled(
              menuItem,
              hasInternet: hasInternet,
              nearbyDetectionEnabled: selectedSystems.isNotEmpty,
            );
            final onTap = disabled || menuItem.onTap == null
                ? null
                : () => menuItem.onTap!(context);

            return Column(
              children: [
                InkWell(
                  onTap: onTap,
                  child: Opacity(
                    opacity: disabled ? 0.4 : 1.0,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 25.0,
                        vertical: 12.0,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(width: 70, height: 90, child: menuItem.icon),
                          SizedBox(
                            width: MediaQuery.sizeOf(context).width * 0.08,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [menuItem.title, menuItem.widget],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
