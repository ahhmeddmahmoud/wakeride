import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class _SmartWakeUpAlertScreenState extends State<SmartWakeUpAlertScreen>
    with SingleTickerProviderStateMixin {
  // Always dark by design (mockup: Wake-Up Alert).
  static const Color _bg = Color(0xFF0B1220);
  static const Color _card = Color(0xFF111B2D);
  static const Color _border = Color(0xFF29364A);
  static const Color _textSecondary = Color(0xFFAAB6C8);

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
        backgroundColor: _bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              children: [
                // الجرس + النصوص متوسّطين في المساحة المتاحة
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) {
                    final t = Curves.easeInOut.transform(_pulse.value);
                    return Transform.scale(
                      scale: 1 + 0.06 * t,
                      child: Container(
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
                              color: AppColors.alertRed
                                  .withValues(alpha: 0.25 + 0.2 * t),
                              blurRadius: 30 + 20 * t,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: child,
                      ),
                    );
                  },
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
                // اسم الوجهة بيظهر في الكبسولة تحت بس (من غير تكرار،
                // وعشان الاسم العربي ما يلخبطش اتجاه الجملة الإنجليزي)
                Text(
                  'You are within $radius meters of your stop.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, color: _textSecondary),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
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
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                        ],
                      ),
                    ),
                  ),
                ),
                // الأزرار مثبتة في آخر الشاشة جنب الإبهام
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.alertRed,
                      foregroundColor: Colors.white,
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
        ),
      ),
    );
  }
}