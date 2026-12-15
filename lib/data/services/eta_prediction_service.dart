import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../models/trip_model.dart';
import 'eta_estimate.dart';

class EtaPredictionService {
  /// The ML model stops growing at about 65 minutes for long distances, so it
  /// is not asked beyond this.
  static const double _longTripKm = 50;

  /// Learns from completed trips on-device: repeated routes use the recent
  /// median, then same-mode trips use linear regression, then a typical
  /// average trip speed for the mode.
  static EtaEstimate estimate({
    required double distanceKm,
    required List<TripModel> history,
    TransportMode transportMode = TransportMode.bus,
    LatLng? startLocation,
    LatLng? destinationLocation,
  }) {
    if (distanceKm <= 0) {
      return const EtaEstimate(
        minutes: 1,
        usesPersonalHistory: false,
      );
    }

    final modeHistory = history
        .where((trip) =>
            trip.transportMode == transportMode &&
            trip.isCompleted &&
            !trip.endedEarly &&
            trip.startedFromGps &&
            !trip.isStarterData &&
            trip.distanceKm > 0 &&
            trip.durationMinutes > 0 &&
            trip.distanceKm / (trip.durationMinutes / 60) <=
                _maximumPlausibleSpeed(transportMode))
        .toList();
    if (startLocation != null && destinationLocation != null) {
      const routeMatchMeters = 350.0;
      const distance = Distance();
      final routeHistory = modeHistory.where((trip) {
        final startGap = distance.as(
          LengthUnit.Meter,
          startLocation,
          trip.startLocation,
        );
        final destinationGap = distance.as(
          LengthUnit.Meter,
          destinationLocation,
          trip.destinationLocation,
        );
        return startGap <= routeMatchMeters &&
            destinationGap <= routeMatchMeters;
      }).toList()
        ..sort((a, b) => b.dateTime.compareTo(a.dateTime));

      if (routeHistory.length >= 2) {
        final recentDurations = routeHistory
            .take(5)
            .map((trip) => trip.durationMinutes)
            .toList()
          ..sort();
        final middle = recentDurations.length ~/ 2;
        final median = recentDurations.length.isOdd
            ? recentDurations[middle].toDouble()
            : (recentDurations[middle - 1] + recentDurations[middle]) / 2;
        final minimumDuration = TripModel.minimumPlausibleDurationMinutes(
          distanceKm,
          transportMode,
        );
        return EtaEstimate(
          minutes: median
              .round()
              .clamp(minimumDuration, 1440)
              .toInt(),
          usesPersonalHistory: true,
        );
      }
    }
    if (modeHistory.length >= 2) {
      final personalEstimate = _regressionEstimate(
        distanceKm: distanceKm,
        trips: modeHistory,
        transportMode: transportMode,
      );
      if (personalEstimate != null) {
        return EtaEstimate(
          minutes: personalEstimate,
          usesPersonalHistory: true,
        );
      }
      final medianSpeed = _median(modeHistory
          .map((trip) => trip.distanceKm / (trip.durationMinutes / 60))
          .toList());
      if (medianSpeed > 0) {
        final minimum = TripModel.minimumPlausibleDurationMinutes(
          distanceKm,
          transportMode,
        );
        return EtaEstimate(
          minutes: (distanceKm / medianSpeed * 60)
              .round()
              .clamp(minimum, 1440)
              .toInt(),
          usesPersonalHistory: true,
        );
      }
    }

    // No synthetic starter curve: the old starter samples (source == 'starter')
    // were city-speed (~20 km/h) and are skipped above, although such documents
    // may still exist in Firestore. A cold start uses a typical average trip
    // speed instead, then real completed trips take over above. Long trips run
    // mostly on highways, so city speeds do not apply.
    final speedKmH = distanceKm > _longTripKm
        ? 60.0
        : switch (transportMode) {
            // Egyptian microbus average including stops: ~40 km/h on
            // highway routes, which is where it is mostly used.
            TransportMode.microbus => 40.0,
            TransportMode.bus => 20.0,
          };
    return EtaEstimate(
      minutes: (distanceKm / speedKmH * 60).round().clamp(5, 1440),
      usesPersonalHistory: false,
    );
  }

  /// ML model served locally by the FastAPI service in ml_api/. Falls back to
  /// the on-device estimate when the API is unreachable.
  /// Override with --dart-define=ML_API_URL=https://your-server (the default
  /// only works on the home Wi-Fi while the API runs on the same PC).
  static const String _mlApiBaseUrl = String.fromEnvironment(
    'ML_API_URL',
    defaultValue: 'http://192.168.1.5:8000',
  );

  /// Sent as X-API-Key when set. It must match WAKERIDE_API_KEY on the server.
  static const String _mlApiKey = String.fromEnvironment('ML_API_KEY');

  static Future<EtaEstimate> estimateWithMl({
    required double distanceKm,
    required List<TripModel> history,
    TransportMode transportMode = TransportMode.bus,
    LatLng? startLocation,
    LatLng? destinationLocation,
    double? roadDistanceKm,
  }) async {
    // The person's own trips beat the general model: when there are enough
    // matching ones, use them and skip the API.
    final personal = estimate(
      distanceKm: distanceKm,
      history: history,
      transportMode: transportMode,
      startLocation: startLocation,
      destinationLocation: destinationLocation,
    );
    if (personal.usesPersonalHistory) return personal;
    // The model was trained on road distances, so prefer the road distance
    // when the routing service answered.
    final mlDistanceKm = roadDistanceKm != null && roadDistanceKm > 0
        ? roadDistanceKm
        : distanceKm;
    if (mlDistanceKm > _longTripKm) {
      return estimate(
        distanceKm: mlDistanceKm,
        history: const [],
        transportMode: transportMode,
      );
    }
    try {
      final now = DateTime.now();
      final uri = Uri.parse('$_mlApiBaseUrl/predict').replace(queryParameters: {
        'distance_km': mlDistanceKm.toString(),
        'hour': now.hour.toString(),
        'day_of_week': (now.weekday - 1).toString(),
        'mode': transportMode.name,
      });
      final response = await http
          .get(uri, headers: {
            if (_mlApiKey.isNotEmpty) 'X-API-Key': _mlApiKey,
          })
          .timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final minutes = (data['duration_minutes'] as num).round();
        if (minutes > 0) {
          return EtaEstimate(
            minutes: minutes,
            usesPersonalHistory: false,
          );
        }
      }
    } catch (_) {
      // API offline or slow: fall back to the on-device estimate.
    }
    return personal;
  }

  static int? _regressionEstimate({
    required double distanceKm,
    required List<TripModel> trips,
    required TransportMode transportMode,
  }) {
    final meanDistance =
        trips.fold<double>(0, (total, trip) => total + trip.distanceKm) /
            trips.length;
    final meanMinutes =
        trips.fold<double>(0, (total, trip) => total + trip.durationMinutes) /
            trips.length;

    double covariance = 0;
    double distanceVariance = 0;
    for (final trip in trips) {
      final distanceDelta = trip.distanceKm - meanDistance;
      covariance += distanceDelta * (trip.durationMinutes - meanMinutes);
      distanceVariance += distanceDelta * distanceDelta;
    }

    if (distanceVariance <= 0) return null;
    final slope = covariance / distanceVariance;
    if (slope <= 0) return null;
    final intercept = meanMinutes - slope * meanDistance;
    final minimumDuration = TripModel.minimumPlausibleDurationMinutes(
      distanceKm,
      transportMode,
    );
    return (slope * distanceKm + intercept)
        .round()
        .clamp(minimumDuration, 1440)
        .toInt();
  }

  static double _median(List<double> values) {
    if (values.isEmpty) return 0;
    values.sort();
    final middle = values.length ~/ 2;
    return values.length.isOdd
        ? values[middle]
        : (values[middle - 1] + values[middle]) / 2;
  }

  /// Maximum believable AVERAGE speed for a whole trip, stops and traffic
  /// included. Trips faster than this are tests or GPS glitches and must
  /// not teach the estimator.
  static double _maximumPlausibleSpeed(TransportMode mode) => switch (mode) {
        TransportMode.microbus => 80,
        TransportMode.bus => 70,
      };
}
