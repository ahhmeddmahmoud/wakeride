import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/app_ui.dart';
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

  Widget _toggleRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        minHeight: 64,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: AppColors.primaryInk),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.darkNavy,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style:
                        TextStyle(fontSize: 13, color: AppColors.secondaryText),
                  ),
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final prefs = context.watch<UserPrefsService>();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: AppBackHeader(title: 'Notification Settings'),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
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
                    Column(
                      children: [
                        _toggleRow(
                          icon: Icons.volume_up_rounded,
                          title: 'Alarm Sound',
                          subtitle:
                              'Play the alarm sound when you approach your stop',
                          value: prefs.notifSoundEnabled,
                          onChanged: prefs.setNotifSoundEnabled,
                        ),
                        _toggleRow(
                          icon: Icons.vibration_rounded,
                          title: 'Alarm Vibration',
                          subtitle: 'Vibrate when you approach your stop',
                          value: prefs.notifVibrationEnabled,
                          onChanged: prefs.setNotifVibrationEnabled,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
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
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          'Both are off - the wake-up alarm will stay silent.',
                          style:
                              TextStyle(fontSize: 13, color: AppColors.alert),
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
