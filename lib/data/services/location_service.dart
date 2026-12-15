import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Why location can or cannot be used right now.
enum LocationAccess { ready, serviceOff, denied }

class LocationService {
  /// The one location permission check. Asks for permission when it has not
  /// been decided yet. Callers that show a message use this to tell a switched
  /// off Location apart from a refused permission.
  static Future<LocationAccess> requestAccess() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.serviceOff;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return LocationAccess.denied;
    }
    return LocationAccess.ready;
  }

  static Future<bool> checkPermissions() async =>
      await requestAccess() == LocationAccess.ready;

  static Future<void> openSettings() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  static Future<Position?> getCurrentPosition() async {
    try {
      bool hasPermission = await checkPermissions();
      if (!hasPermission) return null;
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  static Stream<Position> getPositionStream() {
    final LocationSettings settings = defaultTargetPlatform ==
            TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
            intervalDuration: const Duration(seconds: 10),
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'WakeRide trip is active',
              notificationText:
                  'Monitoring your location and alerting near your stop.',
              notificationChannelName: 'Active trip tracking',
              notificationIcon: AndroidResource(
                name: 'ic_notification',
                defType: 'drawable',
              ),
              enableWakeLock: true,
              setOngoing: true,
            ),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
          );
    return Geolocator.getPositionStream(
      locationSettings: settings,
    );
  }
}
