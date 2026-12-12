import 'geofence_service.dart';

/// The alarm decisions, kept free of plugins so that they can be tested.
class AlarmRules {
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