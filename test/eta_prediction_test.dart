import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:wakeride/data/models/trip_model.dart';
import 'package:wakeride/data/services/app_services.dart';
import 'package:wakeride/data/services/starter_eta_data.dart';

TripModel sampleTrip(String id, double km, int minutes,
        {bool starter = false}) =>
    TripModel(
      id: id,
      title: id,
      startLocationName: 'A',
      destinationName: 'B',
      startLocation: const LatLng(30, 31),
      destinationLocation: const LatLng(30.1, 31.1),
      alertRadiusMeters: 300,
      dateTime: DateTime.utc(2026, 1, 1),
      durationMinutes: minutes,
      distanceKm: km,
      isStarterData: starter,
      transportMode: TransportMode.bus,
    );

void main() {
  test('uses a bounded typical-speed estimate with no history', () {
    final estimate = EtaPredictionService.estimate(distanceKm: 20, history: []);
    expect(estimate.minutes, 60);
    expect(estimate.trainingTripCount, 0);
    expect(estimate.usesPersonalHistory, isFalse);
  });

  test('uses recent matching personal trips for repeated routes', () {
    final history = [
      sampleTrip('one', 10, 30),
      sampleTrip('two', 10, 40),
      sampleTrip('starter', 10, 15, starter: true),
    ];
    final estimate = EtaPredictionService.estimate(
      distanceKm: 10,
      history: history,
      startLocation: const LatLng(30, 31),
      destinationLocation: const LatLng(30.1, 31.1),
    );
    expect(estimate.minutes, 35);
    expect(estimate.usesPersonalHistory, isTrue);
    expect(estimate.usesStarterData, isFalse);
  });

  test('returns one minute for zero distance', () {
    expect(
        EtaPredictionService.estimate(distanceKm: 0, history: []).minutes, 1);
  });

  test('learns a duration curve from completed same-mode history', () {
    final estimate = EtaPredictionService.estimate(
      distanceKm: 15,
      history: [sampleTrip('short', 5, 25), sampleTrip('long', 20, 80)],
    );
    expect(estimate.minutes, 62);
    expect(estimate.usesPersonalHistory, isTrue);
  });

  test('starter samples are labeled and cover every transport mode', () {
    final samples = StarterEtaData.firestoreDocuments();
    expect(samples, hasLength(TransportMode.values.length * 5));
    expect(samples.every((sample) => sample['source'] == 'starter'), isTrue);
    expect(samples.every((sample) => sample['isCompleted'] == true), isTrue);
  });
}
