import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';

/// مفتاح التنقل العام — بنستخدمه عشان نفتح شاشة التنبيه من الإشعار.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// بيقرا موقعك وانت ماشي، ولما تقرب من المحطة بيطلع تنبيه بصوت ويفتح شاشة التنبيه.
class GeofenceService {
  GeofenceService._();
  static final GeofenceService instance = GeofenceService._();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  bool _ready = false;
  bool _alerted = false;
  bool _tracking = false;

  double _destLat = 0;
  double _destLng = 0;
  double _radius = 500;
  String _destName = '';

  Future<void> init() async {
    if (_ready) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await _notifications.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == 'wakeup') {
          appNavigatorKey.currentState?.pushNamed('/wakeup_alert');
        }
      },
    );

    final androidImpl = _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();

    _ready = true;
  }

  Future<bool> ensureLocationPermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) return false;
    return permission != LocationPermission.denied;
  }

  /// يبدأ المتابعة. بيرجع false لو الإذن مرفوض.
  Future<bool> start({
    required double lat,
    required double lng,
    required String name,
    double radiusMeters = 500,
    double? startLat,
    double? startLng,
  }) async {
    await init();
    final allowed = await ensureLocationPermission();
    if (!allowed) return false;

    _destLat = lat;
    _destLng = lng;
    _destName = name;
    _radius = radiusMeters;
    _alerted = false;

    _tracking = true;

    // Don't feed the last known position when the trip start is already
    // inside the alert radius (it would fire instantly).
    final startInsideRadius = startLat != null &&
        startLng != null &&
        distanceMeters(startLat, startLng, lat, lng) <= radiusMeters;
    if (startInsideRadius) {
      debugPrint('Geofence: trip start is inside the alert radius, '
          'skipping the last known position.');
      return true;
    }

    // آخر موقع معروف: بيخلّي التنبيه يشتغل على طول من غير ما نستنى GPS.
    // بس بنتجاهله لو أقدم من دقيقة (موقع قديم ممكن يطلع تنبيه غلط).
    final last = await Geolocator.getLastKnownPosition();
    if (last != null) {
      final age = DateTime.now().difference(last.timestamp);
      if (age <= const Duration(seconds: 60)) {
        handlePosition(last);
      } else {
        debugPrint('Geofence: ignoring a stale last known position.');
      }
    }

    return true;
  }

  /// بيناديها TripRepository مع كل تحديث موقع (من الـ foreground service).
  /// كده التنبيه شغال حتى والشاشة مقفولة، من غير ستريم تاني.
  void handlePosition(Position pos) {
    if (!_tracking || _alerted) return;
    final d =
        distanceMeters(pos.latitude, pos.longitude, _destLat, _destLng);
    if (d <= _radius) {
      _alerted = true;
      _showWakeAlert(d);
    }
  }

  /// بعد الـ snooze: نسمح للتنبيه إنه يطلع تاني.
  void rearm() {
    _alerted = false;
  }

  Future<void> stop() async {
    _tracking = false;
    _alerted = false;
    // Remove the ongoing alert notification (id 1) so it does not stay stuck
    // after the trip ends.
    try {
      await _notifications.cancel(1);
    } catch (_) {
      // Nothing to cancel if the plugin was never initialized.
    }
  }

  Future<void> _showWakeAlert(double remainingMeters) async {
    const details = AndroidNotificationDetails(
      'wakeride_alarm',
      'WakeRide Alarm',
      channelDescription: 'تنبيه قبل ما توصل لمحطتك',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      ongoing: true,
      autoCancel: true,
    );

    await _notifications.show(
      1,
      'قربت من $_destName',
      'فاضل ${remainingMeters.round()} متر على محطتك. اصحى!',
      const NotificationDetails(android: details),
      payload: 'wakeup',
    );
  }

  /// مسافة بين نقطتين بالمتر (Haversine).
  static double distanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadius = 6371000.0;
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * earthRadius * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _toRadians(double degrees) => degrees * math.pi / 180;
}
