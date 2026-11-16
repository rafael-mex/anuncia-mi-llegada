import 'package:flutter/material.dart';

class ReverseButton extends StatelessWidget {
  const ReverseButton({
    super.key,
    required this.direction,
    this.isBusy = false,
    required this.onTap,
  });

  /// Dirección actual (0 = ida, 1 = regreso). Se usa para animar el giro.
  final int direction;

  /// Mientras carga la otra dirección, se deshabilitará el toque.
  final bool isBusy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Invertir dirección',
      child: Tooltip(
        message: 'Invertir dirección',
        child: AnimatedRotation(
          // Gira 180° al cambiar de dirección
          turns: direction == 0 ? 0.0 : 0.5,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: const CircleBorder(),
              highlightColor: Colors.transparent,
              splashColor: Colors.transparent,
              onTap: isBusy ? null : onTap,
              child: Opacity(
                opacity: isBusy ? 0.8 : 0.9,
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(
                    Icons.swap_vert_circle,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
