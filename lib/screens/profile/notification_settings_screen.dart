import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/services/user_prefs_service.dart';

class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  // حدود أوضح في الوضع الفاتح (زي باقي الشاشات)
  static Color get _strongBorder =>
      AppColors.isDarkMode ? AppColors.border : const Color(0xFFCDD1E0);

  Widget _toggleRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.secondary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: AppColors.primaryInk),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.darkNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style:
                      TextStyle(fontSize: 12, color: AppColors.secondaryText),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final prefs = context.watch<UserPrefsService>();

    return Scaffold(
      // أبيض نقي في الوضع الفاتح (زي باقي الشاشات)، ومن الـ theme في الداكن
      backgroundColor:
          AppColors.isDarkMode ? AppColors.background : Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: نفس مقاسات باقي الشاشات (فوق 20، ارتفاع 40)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.maybePop(context),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _strongBorder),
                        ),
                        child: Icon(Icons.arrow_back_ios_new_rounded,
                            size: 18, color: AppColors.darkNavy),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Notification Settings',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.darkNavy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'These are master switches for the wake-up alarm. They apply on top of the alert type you pick for each trip.',
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: AppColors.secondaryText),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _strongBorder),
                      ),
                      child: Column(
                        children: [
                          _toggleRow(
                            icon: Icons.volume_up_rounded,
                            title: 'Alarm Sound',
                            subtitle:
                                'Play the alarm sound when you approach your stop',
                            value: prefs.notifSoundEnabled,
                            onChanged: prefs.setNotifSoundEnabled,
                          ),
                          Divider(height: 1, color: AppColors.border),
                          _toggleRow(
                            icon: Icons.vibration_rounded,
                            title: 'Alarm Vibration',
                            subtitle: 'Vibrate when you approach your stop',
                            value: prefs.notifVibrationEnabled,
                            onChanged: prefs.setNotifVibrationEnabled,
                          ),
                        ],
                      ),
                    ),
                    if (!prefs.notifSoundEnabled &&
                        !prefs.notifVibrationEnabled)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                          'Both are off - the wake-up alarm will stay silent.',
                          style: TextStyle(
                              fontSize: 13, color: AppColors.alertRed),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}