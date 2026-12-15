import 'package:flutter_test/flutter_test.dart';
import 'package:wakeride/data/services/alarm_rules.dart';
import 'package:wakeride/data/services/geofence_service.dart';

void main() {
  test('the radius grows with speed and never shrinks', () {
    expect(GeofenceService.effectiveRadius(500, 0), 500);
    expect(GeofenceService.effectiveRadius(500, 30), 600);
  });

  test('the last call zone stays close to the stop', () {
    expect(AlarmRules.finalZoneMeters(200, 0), 100);
    expect(AlarmRules.finalZoneMeters(1000, 0), 150);
    expect(AlarmRules.finalZoneMeters(500, 25), 250);
  });

  test('a weak fix is rejected', () {
    bool usable(double accuracy, double speed) => AlarmRules.isUsableFix(
        accuracyMeters: accuracy, radiusMeters: 500, speedMps: speed);
    expect(usable(20, 0), isTrue);
    expect(usable(550, 0), isFalse);
    expect(usable(550, 30), isTrue);
  });

  test('the time fallback rings only close to arrival', () {
    bool ring(int elapsed) => AlarmRules.shouldRingByTime(
        elapsedSec: elapsed,
        durationMinutes: 20,
        distanceKm: 10,
        radiusMeters: 500);
    expect(ring(600), isFalse);
    expect(ring(1100), isFalse);
    expect(ring(1150), isTrue);
    expect(ring(1300), isTrue);
  });
}