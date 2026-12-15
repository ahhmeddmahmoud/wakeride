import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/notification_service.dart';
import '../../data/services/trip_repository.dart';
import '../../data/services/alarm_service.dart';
import '../../data/services/user_prefs_service.dart';
import '../widgets/wakeride_mark.dart';

class SmartWakeUpAlertScreen extends StatefulWidget {
  const SmartWakeUpAlertScreen({super.key});

  @override
  State<SmartWakeUpAlertScreen> createState() => _SmartWakeUpAlertScreenState();
}

class _SmartWakeUpAlertScreenState extends State<SmartWakeUpAlertScreen> {
  // Prevents double taps on the buttons while an action runs.
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final tripRepo = Provider.of<TripRepository>(context, listen: false);
    final prefs = Provider.of<UserPrefsService>(context, listen: false);
    final trip = tripRepo.activeTrip;

    UserPrefsService.logEvent(
      type: 'wake_alert',
      title: 'Wake-up alert',
      body: 'Approaching ${trip?.destinationName ?? 'your destination'}',
    );

    NotificationService.alertScreenOpen = true;

    // Respect the alert type chosen in Trip Setup (also covers Test Alert,
    // where the geofence never fired).
    // Trip alert type AND the master switches in Notification Settings.
    // TripRepository may have started the alarm before this screen opened
    // (without honoring the settings switches), so stop it first and start it
    // with the right values, instead of letting it double up or keep playing
    // when the user turned sound off in settings.
    AlarmService.stopAlarm().then((_) => AlarmService.startAlarm(
          sound: (trip?.alertSound ?? true) && prefs.notifSoundEnabled,
          vibration:
              (trip?.alertVibration ?? true) && prefs.notifVibrationEnabled,
        ));
  }

  @override
  void dispose() {
    NotificationService.alertScreenOpen = false;
    super.dispose();
  }

  Future<void> _dismissAndEndTrip(
      BuildContext context, TripRepository tripRepo) async {
    if (_busy) return;
    _busy = true;
    try {
      await AlarmService.stopAlarm();
      tripRepo.dismissAlert();
      await tripRepo.endTrip();

      if (context.mounted) {
        Navigator.pushReplacementNamed(context, '/trip_completed');
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _snooze(BuildContext context, TripRepository tripRepo) async {
    if (_busy) return;
    _busy = true;
    // Grab the messenger and navigator before any await.
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await AlarmService.stopAlarm();
      final wait = _snoozeText(tripRepo.snoozeDuration);
      tripRepo.snoozeAlert();

      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: Text('Snoozed - rings again in $wait, '
                'or sooner near your stop.'),
          ),
        );
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _stopAlarmAndGoBack(
      BuildContext context, TripRepository tripRepo) async {
    if (_busy) return;
    _busy = true;
    final navigator = Navigator.of(context);
    try {
      await AlarmService.stopAlarm();
      tripRepo.dismissAlert();

      if (mounted) {
        navigator.pop();
      }
    } finally {
      _busy = false;
    }
  }

  String _snoozeText(Duration wait) =>
      wait.inSeconds < 60 ? '${wait.inSeconds} sec' : '${wait.inMinutes} min';

  @override
  Widget build(BuildContext context) {
    final tripRepo = Provider.of<TripRepository>(context, listen: false);
    final trip = tripRepo.activeTrip;
    final radius =
        (trip?.alertRadiusMeters ?? TripModel.defaultAlertRadiusMeters).toInt();
    final remaining = context
        .select<TripRepository, double?>((r) => r.remainingDistanceMeters);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final snoozeText = _snoozeText(
        context.select<TripRepository, Duration>((r) => r.snoozeDuration));

    // The real distance when there is a GPS fix, otherwise the alert radius
    // the rider chose (never a fixed number).
    final String distanceText = remaining == null
        ? 'Your stop is within $radius m.'
        : remaining < 1000
            ? 'Your stop is ${remaining.round()} m away.'
            : 'Your stop is ${(remaining / 1000).toStringAsFixed(1)} km away.';

    // Back (button or gesture) only snoozes, so the alarm comes back.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _snooze(context, tripRepo);
      },
      // The hero sky is light in both themes, so the status bar icons are dark.
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.white,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: Scaffold(
          // This screen is always a bright "morning" page.
          backgroundColor: Colors.white,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final height = constraints.maxHeight;
              final natural = width * 1350 / 1170;
              final heroHeight = math.min(
                natural,
                math.max(natural * 0.7,
                    math.min(height * 0.42, math.max(200.0, height - 420))),
              );
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: height),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _hero(width, heroHeight, dark),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: const Text(
                                  'Wake up!',
                                  style: TextStyle(
                                    fontSize: 44,
                                    height: 1.1,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.lightText,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                distanceText,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: AppColors.lightMuted,
                                  fontFeatures: kTabularFigures,
                                ),
                              ),
                              const SizedBox(height: 10),
                              // Destination name on its own line so an Arabic
                              // name does not mix up the direction of the
                              // English sentence.
                              Text(
                                trip?.destinationName ?? 'Your destination',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 26,
                                  height: 1.25,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.lightText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        // Buttons pinned to the bottom, within thumb reach.
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.lightText,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size.fromHeight(64),
                                    textStyle: const TextStyle(
                                      fontFamily: 'IBMPlexSansArabic',
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  onPressed: () =>
                                      _dismissAndEndTrip(context, tripRepo),
                                  child: const Text("I'm Awake - End Trip"),
                                ),
                                const SizedBox(height: 10),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: dark
                                        ? const Color(0xFFBFE0FB)
                                        : AppColors.lightSurface,
                                    foregroundColor: AppColors.lightText,
                                    elevation: 0,
                                    minimumSize: const Size.fromHeight(56),
                                    textStyle: const TextStyle(
                                      fontFamily: 'IBMPlexSansArabic',
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  onPressed: () => _snooze(context, tripRepo),
                                  child: Text('Snooze $snoozeText'),
                                ),
                                const SizedBox(height: 4),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.lightText,
                                    minimumSize: const Size.fromHeight(48),
                                    textStyle: const TextStyle(
                                      fontFamily: 'IBMPlexSansArabic',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onPressed: () =>
                                      _stopAlarmAndGoBack(context, tripRepo),
                                  child: const Text('View on Map'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _hero(double width, double height, bool dark) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: Image.asset(
              dark
                  ? 'assets/images/hero_wake_dark.png'
                  : 'assets/images/hero_wake_light.png',
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
              cacheWidth:
                  (width * MediaQuery.devicePixelRatioOf(context)).round(),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                // The logo is a brand mark: keep it one size.
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.0,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      WakeRideMark(size: 32),
                      SizedBox(width: 10),
                      Text(
                        'WakeRide',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.lightText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
