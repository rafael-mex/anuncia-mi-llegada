import 'package:anuncia_mi_llegada/config/router/fade_slide_page.dart';
import 'package:anuncia_mi_llegada/main.dart';
import 'package:anuncia_mi_llegada/presentation/screens/screens.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Clave del Navigator raíz: permite mostrar diálogos y mensajes desde el
/// gesto de sacudida, que se dispara fuera del árbol de pantallas.
final rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/splash',
  routes: [
    GoRoute(
      path: '/splash',
      name: 'splash',
      pageBuilder: (context, state) =>
          const FadeSlidePage<void>(child: SplashScreen()),
    ),
    GoRoute(
      path: '/',
      name: SelectorScreen.name,
      pageBuilder: (context, state) =>
          const FadeSlidePage<void>(child: SelectorScreen()),
    ),
    GoRoute(
      path: '/settings',
      name: SettingsScreen.name,
      pageBuilder: (context, state) =>
          FadeSlidePage<void>(child: SettingsScreen(version: appVersion)),
    ),
    GoRoute(
      path: '/nearby_transports',
      name: NearbyTransportsScreen.name,
      pageBuilder: (context, state) =>
          const FadeSlidePage<void>(child: NearbyTransportsScreen()),
    ),
    GoRoute(
      path: '/nearby_stations',
      name: NearbyStationsScreen.name,
      pageBuilder: (context, state) =>
          const FadeSlidePage<void>(child: NearbyStationsScreen()),
    ),
    GoRoute(
      path: '/history',
      name: HistoryScreen.name,
      pageBuilder: (context, state) =>
          const FadeSlidePage<void>(child: HistoryScreen()),
    ),
    GoRoute(
      path: '/custom_location',
      name: CustomLocationScreen.name,
      pageBuilder: (context, state) =>
          const FadeSlidePage<void>(child: CustomLocationScreen()),
    ),
  ],
);
