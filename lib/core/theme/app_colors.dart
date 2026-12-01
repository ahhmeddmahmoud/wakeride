import 'package:flutter/material.dart';

class AppColors {
  static bool isDarkMode = false;

  // Brand
  static const Color primary = Color(0xFF2563EB); // WakeRide Blue
  static const Color accent = Color(0xFF3B82F6); // Light Blue
  static const Color alertRed = Color(0xFFE11D48); // Alert Red

  // Pin colors used in trip lists (Home, History, Saved)
  static const Color pinOrange = Color(0xFFF59E0B);
  static const Color pinGreen = Color(0xFF10B981);

  static Color get secondary =>
      isDarkMode ? const Color(0xFF22324B) : const Color(0xFFE0F2FE);
  static Color get background =>
      isDarkMode ? const Color(0xFF0B1220) : const Color(0xFFF8FAFC);
  static Color get darkNavy =>
      isDarkMode ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
  static Color get secondaryText =>
      isDarkMode ? const Color(0xFFAAB6C8) : const Color(0xFF475569);
  static Color get cardBg =>
      isDarkMode ? const Color(0xFF111B2D) : Colors.white;
  static Color get border =>
      isDarkMode ? const Color(0xFF29364A) : const Color(0xFFE2E8F0);
}
