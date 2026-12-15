import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'app_services.dart';
import 'package:geolocator/geolocator.dart';

/// Global navigator key, used to open the wake-up screen from the notification.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// Reads your position while you ride and, when you get close to the stop,
/// posts an alert with sound and opens the wake-up screen.
class GeofenceService {
  GeofenceService._();
  static final GeofenceService instance = GeofenceService._();

  bool _ready = false;
  bool _alerted = false;
  bool _tracking = false;

  /// true while the latest GPS readings are being ignored because their
  /// accuracy is worse than the alert radius. The trip screen can listen to
  /// it and show "GPS signal weak".
  final ValueNotifier<bool> weakSignal = ValueNotifier<bool>(false);

  double _destLat = 0;
  double _destLng = 0;
  double _radius = 500;
  String _destName = '';

  Future<void> init() async {
    if (_ready) return;
    await NotificationService.initialize();
    await NotificationService.requestNotificationPermission();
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

  /// Starts tracking. Returns false if location permission is denied.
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
    weakSignal.value = false;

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

    // Last known position: lets the alert work right away without waiting for
    // GPS, but it is ignored if older than a minute (a stale position could
    // raise a false alert).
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

  /// GPS reads the position about every 10 seconds, so a fast vehicle can pass
  /// a small circle without any reading falling inside it. That is why the
  /// effective radius grows with speed (speed x 20 seconds, capped at 1000 m).
  /// When standing or slow, the radius the user picked is kept as is.
  static double effectiveRadius(double baseRadius, double speedMps) {
    final speed = speedMps.isFinite && speedMps > 0 ? speedMps : 0.0;
    final lookahead = math.min(speed * 20.0, 1000.0);
    return math.max(baseRadius, lookahead);
  }

  /// Called by TripRepository on every location update (from the foreground
  /// service), so the alert works even with the screen off, without a second
  /// stream.
  void handlePosition(Position pos) {
    if (!_tracking || _alerted) return;

    // A GPS reading less accurate than the alert radius is meaningless
    // (buildings, tunnels...), so ignore it and wait for a better one instead
    // of raising a false alert.
    final radius = effectiveRadius(_radius, pos.speed);
    if (pos.accuracy > radius) {
      debugPrint('Geofence: ignoring a low-accuracy reading '
          '(${pos.accuracy.round()} m > ${radius.round()} m).');
      weakSignal.value = true;
      return;
    }
    weakSignal.value = false;

    final d = distanceMeters(pos.latitude, pos.longitude, _destLat, _destLng);
    if (d <= radius) {
      _alerted = true;
      _showWakeAlert(d);
    }
  }

  Future<void> stop() async {
    _tracking = false;
    _alerted = false;
    weakSignal.value = false;
    // Remove the ongoing alert notification (id 1) so it does not stay stuck
    // after the trip ends.
    try {
      await NotificationService.cancel(1);
    } catch (_) {
      // Nothing to cancel if the plugin was never initialized.
    }
  }

  Future<void> _showWakeAlert(double remainingMeters) async {
    try {
      await NotificationService.showAlarmNotification(
        id: 1,
        title: 'Almost at $_destName',
        body: '${remainingMeters.round()} m to your stop. Wake up!',
        payload: 'wakeup',
      );
    } catch (e) {
      // If the notification fails, do not leave _alerted = true or the alert
      // would never fire again. We retry on the next position reading (if the
      // trip is still running).
      debugPrint('Geofence: failed to show the wake alert: $e');
      if (_tracking) _alerted = false;
    }
  }

  /// Distance between two points in meters (Haversine).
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