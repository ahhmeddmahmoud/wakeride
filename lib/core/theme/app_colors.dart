import 'package:flutter/material.dart';

class AppColors {
  static bool isDarkMode = false;

  // Brand: "Night to Sunrise" (coral on deep night blue)
  static const Color primary = Color(0xFFFF6B57); // fills and buttons
  static const Color onPrimary = Color(0xFF141A33); // text on coral
  static const Color accent = primary;
  static const Color alertRed = Color(0xFFC93A31);

  /// Coral is hard to read on white, so text and icons use a deeper shade
  /// in light mode.
  static const Color primaryInkLight = Color(0xFFB93A2B);
  static Color get primaryInk => isDarkMode ? primary : primaryInkLight;

  // Pin colors used in trip lists (Home, History, Saved)
  static const Color pinOrange = Color(0xFFE07A3F);
  static const Color pinGreen = Color(0xFF2F9E6E);

  static Color get secondary =>
      isDarkMode ? const Color(0xFF2A325A) : const Color(0xFFFFE7E2);
  static Color get background =>
      isDarkMode ? const Color(0xFF141A33) : const Color(0xFFF5F6FB);
  static Color get darkNavy =>
      isDarkMode ? const Color(0xFFF1F3FA) : const Color(0xFF141A33);
  static Color get secondaryText =>
      isDarkMode ? const Color(0xFFA9B0CC) : const Color(0xFF565E7D);
  static Color get cardBg =>
      isDarkMode ? const Color(0xFF1F2747) : Colors.white;
  static Color get border =>
      isDarkMode ? const Color(0xFF343D63) : const Color(0xFFE3E6F0);
}
