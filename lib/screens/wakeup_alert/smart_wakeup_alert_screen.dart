import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../data/services/app_services.dart';
import '../../data/services/alarm_service.dart';
import '../../data/services/user_prefs_service.dart';

class SmartWakeUpAlertScreen extends StatefulWidget {
  const SmartWakeUpAlertScreen({super.key});

  @override
  State<SmartWakeUpAlertScreen> createState() => _SmartWakeUpAlertScreenState();
}

class _SmartWakeUpAlertScreenState extends State<SmartWakeUpAlertScreen>
    with SingleTickerProviderStateMixin {
  // A sunrise: from the night of the trip to the morning of arrival.
  static const Color _night = Color(0xFF141A33);
  static const List<Color> _sky = [
    _night,
    Color(0xFF3F2B58),
    Color(0xFF8E3F68),
    Color(0xFFB04862),
  ];

  // نبض خفيف حوالين الجرس عشان الشاشة تلفت النظر
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  // يمنع الضغط المزدوج على الأزرار أثناء تنفيذ العملية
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
    // TripRepository ممكن يكون شغّل المنبّه قبل ما الشاشة تفتح (من غير ما
    // يراعي مفاتيح الإعدادات)، فنوقّفه الأول ونشغّله بالقيم الصح بدل ما
    // يتكرر أو يفضل شغال رغم إن المستخدم قافل الصوت من الإعدادات.
    AlarmService.stopAlarm().then((_) => AlarmService.startAlarm(
          sound: (trip?.alertSound ?? true) && prefs.notifSoundEnabled,
          vibration:
              (trip?.alertVibration ?? true) && prefs.notifVibrationEnabled,
        ));
  }

  @override
  void dispose() {
    NotificationService.alertScreenOpen = false;
    _pulse.dispose();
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
    // نمسك الـ messenger والـ navigator قبل أي await
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await AlarmService.stopAlarm();
      tripRepo.snoozeAlert();

      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Snoozed - the alarm will ring again in 2 minutes.'),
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

  @override
  Widget build(BuildContext context) {
    final tripRepo = Provider.of<TripRepository>(context, listen: false);
    final trip = tripRepo.activeTrip;
    final radius = trip?.alertRadiusMeters.toInt() ?? 300;

    // زرار الرجوع (أو الـ back gesture) يوقّف المنبّه بدل ما يسيبه شغال
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _stopAlarmAndGoBack(context, tripRepo);
      },
      // أيقونات الـ status bar فاتحة عشان تبان على الخلفية الداكنة
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: _night,
          body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: _sky,
                stops: [0.0, 0.45, 0.75, 1.0],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  children: [
                    // الجرس + النصوص متوسّطين في المساحة المتاحة
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _bell(),
                              const SizedBox(height: 32),
                              const Text(
                                'Time to Wake Up!',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'You are within $radius meters of your stop.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    fontSize: 16, color: Colors.white),
                              ),
                              const SizedBox(height: 14),
                              // اسم الوجهة لوحده، عشان الاسم العربي
                              // ما يلخبطش اتجاه الجملة الإنجليزي
                              Text(
                                trip?.destinationName ?? 'Your destination',
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // الأزرار مثبتة في آخر الشاشة جنب الإبهام
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: _night,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => _dismissAndEndTrip(context, tripRepo),
                        child: const Text("I'm Awake - End Trip",
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: _night.withValues(alpha: 0.55),
                          side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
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
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The bell, pulsing inside the same rings that mark the stop on the map.
  Widget _bell() {
    Widget ring(double size, double alpha) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
                color: Colors.white.withValues(alpha: alpha), width: 2),
          ),
        );
    return SizedBox(
      width: 230,
      height: 230,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ring(228, 0.14),
          ring(180, 0.28),
          ring(134, 0.5),
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_pulse.value);
              return Transform.scale(scale: 1 + 0.08 * t, child: child);
            },
            child: const CircleAvatar(
              radius: 46,
              backgroundColor: Colors.white,
              child: Icon(Icons.notifications_active_rounded,
                  size: 48, color: _night),
            ),
          ),
        ],
      ),
    );
  }
}
