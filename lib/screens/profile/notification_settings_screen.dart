import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/alarm_tone.dart';
import '../../data/services/alarm_service.dart';
import '../../data/services/user_prefs_service.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  /// The tone currently playing as a preview, if any.
  String? _previewingId;
  StreamSubscription<void>? _previewDone;

  @override
  void initState() {
    super.initState();
    _previewDone = AlarmService.onPreviewComplete.listen((_) {
      if (mounted) setState(() => _previewingId = null);
    });
  }

  @override
  void dispose() {
    _previewDone?.cancel();
    AlarmService.stopPreview();
    super.dispose();
  }

  Future<void> _togglePreview(AlarmTone tone) async {
    if (_previewingId == tone.id) {
      setState(() => _previewingId = null);
      await AlarmService.stopPreview();
    } else {
      setState(() => _previewingId = tone.id);
      await AlarmService.previewTone(tone.id);
    }
  }

  Widget _toneRow(AlarmTone tone, UserPrefsService prefs) {
    final selected = prefs.alarmToneId == tone.id;
    final playing = _previewingId == tone.id;
    return InkWell(
      onTap: () {
        prefs.setAlarmToneId(tone.id);
        _togglePreview(tone);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 22,
              color: selected ? AppColors.primaryInk : AppColors.secondaryText,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tone.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.darkNavy,
                    ),
                  ),
                  Text(
                    tone.description,
                    style:
                        TextStyle(fontSize: 12, color: AppColors.secondaryText),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: playing ? 'Stop preview' : 'Preview',
              onPressed: () => _togglePreview(tone),
              icon: Icon(
                playing ? Icons.stop_circle_rounded : Icons.play_circle_rounded,
                size: 30,
                color: AppColors.primaryInk,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toneCard(UserPrefsService prefs) {
    final enabled = prefs.notifSoundEnabled;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: IgnorePointer(
        ignoring: !enabled,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _strongBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Text(
                  'Alarm Tone',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.darkNavy,
                  ),
                ),
              ),
              for (final tone in AlarmTone.all) _toneRow(tone, prefs),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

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
                    const SizedBox(height: 16),
                    _toneCard(prefs),
                    if (!prefs.notifSoundEnabled)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Turn on Alarm Sound to choose a tone.',
                          style: TextStyle(
                              fontSize: 12, color: AppColors.secondaryText),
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
