import 'dart:async';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'user_prefs_service.dart';
import 'geofence_service.dart';

class NotificationService {
  /// The one shared notification plugin instance for the whole app.
  static final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();

  /// The one notification channel used for destination alarms.
  static const String alarmChannelId = 'wakeride_alarm';

  static bool _initialized = false;

  /// True while the wake-up screen is showing (the screen sets it itself), so
  /// tapping the notification does not open a second screen on top of it.
  static bool alertScreenOpen = false;

  /// The alert type of the running trip (set by TripRepository).
  static bool tripSound = true;
  static bool tripVibration = true;

  static Future<void> initialize() async {
    if (_initialized) return;
    const androidSettings =
        AndroidInitializationSettings('ic_notification');
    const settings = InitializationSettings(android: androidSettings);
    await plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == 'wakeup' && !alertScreenOpen) {
          appNavigatorKey.currentState?.pushNamed('/wakeup_alert');
        }
      },
    );
    _initialized = true;
  }

  static Future<bool?> requestNotificationPermission() async {
    final androidPlugin = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return androidPlugin?.requestNotificationsPermission();
  }

  /// Android 14+ may not let the alarm open over the lock screen until the
  /// user allows it. This opens that settings page, the first time only.
  static Future<void> requestFullScreenIntentOnce() async {
    const askedKey = 'asked_full_screen_intent';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(askedKey) ?? false) return;
    final androidPlugin = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestFullScreenIntentPermission();
    await prefs.setBool(askedKey, true);
  }

  /// Shows the destination alarm notification (full screen, ongoing).
  static Future<void> showAlarmNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    final switches = await UserPrefsService.alarmSwitches();
    final sound = tripSound && switches.sound;
    final vibration = tripVibration && switches.vibration;
    // Android 8+ takes sound and vibration from the channel, not from the
    // single notification, so each combination needs its own channel.
    final suffix = sound && vibration
        ? ''
        : sound
            ? '_sound'
            : vibration
                ? '_vibration'
                : '_quiet';
    final details = AndroidNotificationDetails(
      '$alarmChannelId$suffix',
      'WakeRide Alarm${suffix.replaceAll('_', ' ')}',
      channelDescription: 'Wakes you before your stop',
      importance: Importance.max,
      priority: Priority.high,
      playSound: sound,
      enableVibration: vibration,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      ongoing: true,
      autoCancel: true,
    );
    await plugin.show(
      id,
      title,
      body,
      NotificationDetails(android: details),
      payload: payload,
    );
  }

  static Future<void> cancel(int id) => plugin.cancel(id);
}
