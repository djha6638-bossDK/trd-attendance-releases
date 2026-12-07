import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Brand mark used across the app (splash, sign-in, home).
///
/// Shows the bundled TRD/KIR logo artwork, clipped to the same rounded tile
/// as before. If the image cannot be loaded for any reason, it falls back
/// to the simple checkmark tile so a missing asset can never break a screen.
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 56,
    this.backgroundColor = AppTheme.white,
    this.iconColor = AppTheme.navy,
  });

  static const String assetPath = 'assets/images/app_logo.png';

  final double size;
  final Color backgroundColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: Image.asset(
          assetPath,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => Icon(
            Icons.fact_check_rounded,
            color: iconColor,
            size: size * 0.54,
          ),
        ),
      ),
    );
  }
}
