import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// The WakeRide logo mark: a rounded square with a ringing bell.
/// Navy with a white bell by day, light blue with a navy bell by night.
class WakeRideMark extends StatelessWidget {
  const WakeRideMark({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: dark ? AppColors.darkPrimary : AppColors.lightText,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: Icon(
          Icons.notifications_active_outlined,
          size: size * 0.58,
          color: dark ? AppColors.darkOnPrimary : Colors.white,
        ),
      ),
    );
  }
}
