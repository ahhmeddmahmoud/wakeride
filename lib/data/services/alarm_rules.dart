import 'geofence_service.dart';

/// The alarm decisions, kept free of plugins so that they can be tested.
class AlarmRules {
  /// Distance for the second, "last call" ring. It is close to the stop (half
  /// the alert radius, at most 150 m) and grows with speed, so that a fast
  /// vehicle does not pass through it between two readings.
  static double finalZoneMeters(double radiusMeters, double speedMps) {
    final speed = speedMps.isFinite && speedMps > 0 ? speedMps : 0.0;
    final base = radiusMeters / 2 < 150 ? radiusMeters / 2 : 150.0;
    final lookahead = speed * 10 > 1000 ? 1000.0 : speed * 10;
    return lookahead > base ? lookahead : base;
  }

  /// A fix weaker than the alert radius cannot be trusted.
  static bool isUsableFix({
    required double accuracyMeters,
    required double radiusMeters,
    required double speedMps,
  }) =>
      accuracyMeters <=
      GeofenceService.effectiveRadius(radiusMeters, speedMps);

  /// Time-based fallback for when the GPS signal is lost.
  static bool shouldRingByTime({
    required int elapsedSec,
    required int durationMinutes,
    required double distanceKm,
    required double radiusMeters,
  }) {
    final totalSec = durationMinutes * 60;
    final avgMps = totalSec > 0 ? (distanceKm * 1000) / totalSec : 0.0;
    final alertSec =
        avgMps > 0.5 ? (radiusMeters / avgMps).clamp(30, 600) : 60;
    return totalSec - elapsedSec <= alertSec;
  }
}