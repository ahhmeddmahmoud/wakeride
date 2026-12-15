import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:wakeride/data/models/trip_model.dart';

void main() {
  final trip = TripModel(
    id: 'trip-1',
    title: 'Home to work',
    startLocationName: 'Home',
    destinationName: 'Work',
    startLocation: const LatLng(30.0, 31.0),
    destinationLocation: const LatLng(30.1, 31.1),
    alertRadiusMeters: 300,
    dateTime: DateTime.utc(2026, 1, 1),
    durationMinutes: 30,
    distanceKm: 12,
    transportMode: TransportMode.microbus,
  );

  test('round trips the JSON representation', () {
    final restored = TripModel.fromJson(trip.toJson());
    expect(restored.id, trip.id);
    expect(restored.startLocation, trip.startLocation);
    expect(restored.destinationLocation, trip.destinationLocation);
    expect(restored.transportMode, TransportMode.microbus);
  });

  test('unknown transport mode safely defaults to bus', () {
    expect(TripModel.transportModeFromValue('rocket'), TransportMode.bus);
  });

  test('clamps duration to physically plausible bounds', () {
    expect(
      TripModel.realisticDurationMinutes(
        durationMinutes: 1,
        distanceKm: 50,
        transportMode: TransportMode.bus,
      ),
      30,
    );
    expect(
      TripModel.realisticDurationMinutes(
        durationMinutes: 2000,
        distanceKm: 1,
        transportMode: TransportMode.bus,
      ),
      1440,
    );
  });

  group('fromFirestore', () {
    final doc = <String, dynamic>{
      'destinationName': 'Work',
      'startLatitude': 30.0,
      'startLongitude': 31.0,
      'destLatitude': 30.1,
      'destLongitude': 31.1,
    };

    test('reads the coordinates and defaults the radius to 500', () {
      final parsed = TripModel.fromFirestore('doc-1', doc)!;
      expect(parsed.startLocation, const LatLng(30.0, 31.0));
      expect(parsed.destinationLocation, const LatLng(30.1, 31.1));
      expect(parsed.alertRadiusMeters, 500);
      expect(TripModel.defaultAlertRadiusMeters, 500);
    });

    test('keeps a stored radius, also when it is an int', () {
      final parsed =
          TripModel.fromFirestore('doc-1', {...doc, 'alertRadiusMeters': 200})!;
      expect(parsed.alertRadiusMeters, 200);
    });

    test('skips a document without coordinates', () {
      for (final key in [
        'startLatitude',
        'startLongitude',
        'destLatitude',
        'destLongitude',
      ]) {
        expect(TripModel.fromFirestore('doc-1', {...doc}..remove(key)), isNull,
            reason: key);
      }
    });
  });
}
