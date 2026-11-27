import 'package:anuncia_mi_llegada/config/connectivity/connectivity_service.dart';
import 'package:anuncia_mi_llegada/config/menu/settings_items.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/icons/gear_icon.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/shared/shared_buttons/keyboard_return_button.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/shared/shared_buttons/wifi_off_button.dart';
import 'package:flutter/material.dart';

class NearbyTransportsScreenLayout extends StatelessWidget {
  final Widget nearbyTransportsView;

  const NearbyTransportsScreenLayout({
    required this.nearbyTransportsView,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Stack(
            children: [
              // ----- Gear Icon ------
              Padding(
                padding: const EdgeInsets.only(top: 20.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GearIcon(),
                    const SizedBox(width: 20),
                    AppIcon(isTruetoggle: false),
                  ],
                ),
              ),
              //-----------------------

              // ----------- Keyboard Return Button ----------------
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 28, top: 36),
                  child: KeyboardReturnButton(),
                ),
              ),
              //---------------------------------------------------

              // ---------------- Wifi Off Button -------------------------
              ValueListenableBuilder<bool>(
                valueListenable: ConnectivityService.isOnline,
                builder: (context, isOnline, _) {
                  return Stack(
                    alignment: Alignment.centerRight,
                    children: [
                      if (!isOnline)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  right: 38,
                                  top: 45,
                                ),
                                child: WifiOffButton(
                                  textContent:
                                      "Revisa el estado de tu conexión.",
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                    ],
                  );
                },
              ),
              //-----------------------------------------------------------
            ],
          ),
          const SizedBox(height: 20),

          // ------ Nearby Transports View ------
          Expanded(child: nearbyTransportsView),
          //-------------------------------------
          const SizedBox(height: 50),
        ],
      ),
    );
  }
}
