import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/alarm_tone.dart';
import '../models/trip_model.dart';

/// One entry in the local notification log.
class AppNotificationEntry {
  final String type; // trip_started, trip_completed, wake_alert, trip_saved
  final String title;
  final String body;
  final DateTime timestamp;

  const AppNotificationEntry({
    required this.type,
    required this.title,
    required this.body,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'type': type,
        'title': title,
        'body': body,
        'ts': timestamp.toIso8601String(),
      };

  static AppNotificationEntry? fromJson(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return AppNotificationEntry(
        type: map['type'] as String? ?? 'info',
        title: map['title'] as String? ?? '',
        body: map['body'] as String? ?? '',
        timestamp:
            DateTime.tryParse(map['ts'] as String? ?? '') ?? DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// App-wide user preferences, persisted with SharedPreferences.
///
/// - [notifSoundEnabled] / [notifVibrationEnabled]: master switches for the
///   wake-up alarm, applied on top of the per-trip alert type.
/// - [defaultAlertRadiusMeters] / [defaultAlertType]: the values Trip Setup
///   starts with (alert type: 0 = Sound, 1 = Vibration, 2 = Sound + Vibration).
/// - Static log methods: a small local notification log (newest first, capped
///   at 50) that powers the Notifications screen. Static so non-widget code
///   (like the trip services) can record events without a BuildContext.
class UserPrefsService extends ChangeNotifier {
  static const _keyNotifSound = 'pref_notif_sound';
  static const _keyNotifVibration = 'pref_notif_vibration';
  static const _keyAlertRadius = 'pref_alert_radius_meters';
  static const _keyAlertType = 'pref_alert_type';
  static const _keyAlarmTone = 'pref_alarm_tone';
  static const _keyNotifLog = 'notification_log';
  static const _keyNotifLastSeen = 'notification_last_seen';
  static const _maxLogEntries = 50;

  /// The saved master switches, for code that has no BuildContext.
  static Future<({bool sound, bool vibration})> alarmSwitches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (
        sound: prefs.getBool(_keyNotifSound) ?? true,
        vibration: prefs.getBool(_keyNotifVibration) ?? true,
      );
    } catch (_) {
      // Better to ring than to stay silent if the settings cannot be read.
      return (sound: true, vibration: true);
    }
  }

  /// The saved alarm tone id, for code that has no BuildContext.
  static Future<String> savedAlarmToneId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return AlarmTone.byId(prefs.getString(_keyAlarmTone)).id;
    } catch (_) {
      return AlarmTone.defaultId;
    }
  }

  String _alarmToneId = AlarmTone.defaultId;
  bool _notifSoundEnabled = true;
  bool _notifVibrationEnabled = true;
  double _defaultAlertRadiusMeters = TripModel.defaultAlertRadiusMeters;
  int _defaultAlertType = 2;

  bool get notifSoundEnabled => _notifSoundEnabled;
  String get alarmToneId => _alarmToneId;
  bool get notifVibrationEnabled => _notifVibrationEnabled;
  double get defaultAlertRadiusMeters => _defaultAlertRadiusMeters;
  int get defaultAlertType => _defaultAlertType;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _notifSoundEnabled = prefs.getBool(_keyNotifSound) ?? true;
    _notifVibrationEnabled = prefs.getBool(_keyNotifVibration) ?? true;
    _defaultAlertRadiusMeters =
        prefs.getDouble(_keyAlertRadius) ?? TripModel.defaultAlertRadiusMeters;
    _defaultAlertType = prefs.getInt(_keyAlertType) ?? 2;
    _alarmToneId = AlarmTone.byId(prefs.getString(_keyAlarmTone)).id;
    notifyListeners();
  }

  Future<void> setAlarmToneId(String id) async {
    _alarmToneId = AlarmTone.byId(id).id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAlarmTone, _alarmToneId);
  }

  Future<void> setNotifSoundEnabled(bool value) async {
    _notifSoundEnabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotifSound, value);
  }

  Future<void> setNotifVibrationEnabled(bool value) async {
    _notifVibrationEnabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotifVibration, value);
  }

  Future<void> setDefaultAlertRadiusMeters(double value) async {
    _defaultAlertRadiusMeters = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyAlertRadius, value);
  }

  Future<void> setDefaultAlertType(int value) async {
    _defaultAlertType = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyAlertType, value);
  }

  // ---------------- Local notification log ----------------

  /// Record an app event (trip started, wake-up alert fired, ...).
  /// Fails silently: logging must never break the feature being logged.
  static Future<void> logEvent({
    required String type,
    required String title,
    String body = '',
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_keyNotifLog) ?? <String>[];
      raw.insert(
        0,
        jsonEncode(AppNotificationEntry(
          type: type,
          title: title,
          body: body,
          timestamp: DateTime.now(),
        ).toJson()),
      );
      if (raw.length > _maxLogEntries) {
        raw.removeRange(_maxLogEntries, raw.length);
      }
      await prefs.setStringList(_keyNotifLog, raw);
    } catch (_) {
      // Logging is best-effort only.
    }
  }

  static Future<List<AppNotificationEntry>> getLog() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_keyNotifLog) ?? <String>[];
      return raw
          .map(AppNotificationEntry.fromJson)
          .whereType<AppNotificationEntry>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> clearLog() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyNotifLog);
    await markAllSeen();
  }

  /// True when the newest log entry is newer than the last time the
  /// Notifications screen was opened.
  static Future<bool> hasUnread() async {
    final entries = await getLog();
    if (entries.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    final lastSeen = prefs.getInt(_keyNotifLastSeen) ?? 0;
    return entries.first.timestamp.millisecondsSinceEpoch > lastSeen;
  }

  static Future<void> markAllSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
        _keyNotifLastSeen, DateTime.now().millisecondsSinceEpoch);
  }
}
