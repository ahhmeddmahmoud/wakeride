import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../data/services/app_services.dart';
import '../../data/services/alarm_service.dart';
import '../../data/services/user_prefs_service.dart';

class SmartWakeUpAlertScreen extends StatefulWidget {
  const SmartWakeUpAlertScreen({super.key});

  @override
  State<SmartWakeUpAlertScreen> createState() => _SmartWakeUpAlertScreenState();
}

class _SmartWakeUpAlertScreenState extends State<SmartWakeUpAlertScreen> {
  // Always dark by design (mockup: Wake-Up Alert).
  static const Color _bg = Color(0xFF0B1220);
  static const Color _card = Color(0xFF111B2D);
  static const Color _border = Color(0xFF29364A);
  static const Color _textSecondary = Color(0xFFAAB6C8);

  @override
  void initState() {
    super.initState();
    final activeTrip =
        Provider.of<TripRepository>(context, listen: false).activeTrip;
    UserPrefsService.logEvent(
      type: 'wake_alert',
      title: 'Wake-up alert',
      body: 'Approaching ${activeTrip?.destinationName ?? 'your destination'}',
    );
    // Respect the alert type chosen in Trip Setup (also covers Test Alert,
    // where the geofence never fired).
    final trip = Provider.of<TripRepository>(context, listen: false).activeTrip;
    final prefs = Provider.of<UserPrefsService>(context, listen: false);
    // Trip alert type AND the master switches in Notification Settings.
    AlarmService.startAlarm(
      sound: (trip?.alertSound ?? true) && prefs.notifSoundEnabled,
      vibration:
          (trip?.alertVibration ?? true) && prefs.notifVibrationEnabled,
    );
  }

  Future<void> _dismissAndEndTrip(
      BuildContext context, TripRepository tripRepo) async {
    await AlarmService.stopAlarm();
    tripRepo.dismissAlert();
    await tripRepo.endTrip();

    if (context.mounted) {
      Navigator.pushReplacementNamed(context, '/trip_completed');
    }
  }

  Future<void> _snooze(BuildContext context, TripRepository tripRepo) async {
    await AlarmService.stopAlarm();
    tripRepo.snoozeAlert();

    if (context.mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Snoozed - the alarm will ring again in 2 minutes.')),
      );
    }
  }

  Future<void> _stopAlarmAndGoBack(
      BuildContext context, TripRepository tripRepo) async {
    await AlarmService.stopAlarm();
    tripRepo.dismissAlert();

    if (context.mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tripRepo = Provider.of<TripRepository>(context, listen: false);
    final trip = tripRepo.activeTrip;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.alertRed.withValues(alpha: 0.12),
                  border: Border.all(
                    color: AppColors.alertRed.withValues(alpha: 0.4),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.alertRed.withValues(alpha: 0.35),
                      blurRadius: 40,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  size: 72,
                  color: AppColors.alertRed,
                ),
              ),
              const SizedBox(height: 36),
              const Text(
                'Time to Wake Up!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'You are within ${trip?.alertRadiusMeters.toInt() ?? 300} meters of ${trip?.destinationName ?? 'your destination'}.',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 15, color: _textSecondary),
              ),
              const SizedBox(height: 20),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.location_on_rounded,
                        size: 16, color: AppColors.alertRed),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        trip?.destinationName ?? 'Your destination',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 44),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.alertRed,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _dismissAndEndTrip(context, tripRepo),
                  child: const Text("I'm Awake - End Trip",
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: _border),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _snooze(context, tripRepo),
                  icon: const Icon(Icons.snooze_rounded, size: 18),
                  label: const Text('Snooze 2 min',
                      style: TextStyle(fontSize: 15)),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => _stopAlarmAndGoBack(context, tripRepo),
                child: const Text('View on Map',
                    style: TextStyle(color: _textSecondary, fontSize: 14)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
