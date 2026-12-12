import 'package:flutter/material.dart';

/// WakeRide palette. Light mode is the day, dark mode is the night.
///
/// The `light*` / `dark*` constants are the two palettes. The getters pick one
/// by [isDarkMode], which the theme controller keeps in sync with the theme.
class AppColors {
  static bool isDarkMode = false;

  // Light palette
  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFEAF3FF);
  static const Color lightText = Color(0xFF0F1B33);
  static const Color lightMuted = Color(0xFF47597F);
  static const Color lightPrimary = Color(0xFF1D5FA8);
  static const Color lightOnPrimary = Color(0xFFFFFFFF);
  static const Color lightAlert = Color(0xFFC23A17);
  // Derived from the palette: a stronger tint for icon chips, and a hairline.
  static const Color lightTint = Color(0xFFD6E7FF);
  static const Color lightBorder = Color(0xFFCFE0F5);

  // Dark palette
  static const Color darkBackground = Color(0xFF0F1B33);
  static const Color darkSurface = Color(0xFF1B2B4C);
  static const Color darkText = Color(0xFFFFFFFF);
  static const Color darkMuted = Color(0xFFA8B8D8);
  static const Color darkPrimary = Color(0xFF6DB8F5);
  static const Color darkOnPrimary = Color(0xFF0F1B33);
  static const Color darkAlert = Color(0xFFFF7A59);
  static const Color darkTint = Color(0xFF2A4170);
  static const Color darkBorder = Color(0xFF2B4068);

  // Brand
  static Color get primary => isDarkMode ? darkPrimary : lightPrimary;
  static Color get onPrimary => isDarkMode ? darkOnPrimary : lightOnPrimary;
  static Color get accent => primary;
  static Color get alert => isDarkMode ? darkAlert : lightAlert;

  /// Light-mode alert color as a constant, only for old const-only call sites
  /// (plan_trip_screen.dart). Everything else should use [alert].
  static const Color alertRed = lightAlert;

  /// Text and icons in the brand color; both primaries already pass AA on
  /// their own background.
  static Color get primaryInk => primary;

  // Pin colors used in trip lists (Home, History, Saved)
  static const Color pinOrange = Color(0xFFE07A3F);
  static const Color pinGreen = Color(0xFF2F9E6E);

  static Color get background => isDarkMode ? darkBackground : lightBackground;

  /// Soft surface: cards, fields and list rows.
  static Color get cardBg => isDarkMode ? darkSurface : lightSurface;

  /// Icon chips and selected states that sit on a [cardBg] surface.
  static Color get secondary => isDarkMode ? darkTint : lightTint;

  /// Main text color.
  static Color get darkNavy => isDarkMode ? darkText : lightText;
  static Color get secondaryText => isDarkMode ? darkMuted : lightMuted;
  static Color get border => isDarkMode ? darkBorder : lightBorder;
}
