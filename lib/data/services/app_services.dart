import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:latlong2/latlong.dart';
import '../models/trip_model.dart';
import 'alarm_service.dart';
import 'user_prefs_service.dart';
import 'geofence_service.dart';

class LocationService {
  static Future<bool> checkPermissions() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return false;
    }
    if (permission == LocationPermission.deniedForever) return false;
    return true;
  }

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
        desiredAccuracy: LocationAccuracy.high,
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

class NotificationService {
  /// The one shared notification plugin instance for the whole app.
  static final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();

  /// The one notification channel used for destination alarms.
  static const String alarmChannelId = 'wakeride_alarm';

  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidSettings);
    await plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == 'wakeup') {
          appNavigatorKey.currentState?.pushNamed('/wakeup_alert');
        }
      },
    );
    _initialized = true;
  }

  static Future<bool?> requestNotificationPermission() async {
    final androidPlugin = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return androidPlugin?.requestNotificationsPermission();
  }

  /// Shows the destination alarm notification (full screen, ongoing).
  static Future<void> showAlarmNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    const details = AndroidNotificationDetails(
      alarmChannelId,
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
    await plugin.show(
      id,
      title,
      body,
      const NotificationDetails(android: details),
      payload: payload,
    );
  }

  static Future<void> cancel(int id) => plugin.cancel(id);
}

class EtaEstimate {
  const EtaEstimate({
    required this.minutes,
    required this.trainingTripCount,
    required this.usesPersonalHistory,
    required this.usesStarterData,
  });
  final int minutes;
  final int trainingTripCount;
  final bool usesPersonalHistory;
  final bool usesStarterData;
}

class EtaPredictionService {
  /// Learns from completed trips on-device: repeated routes use the recent
  /// median, then same-mode trips use linear regression, then a typical speed.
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
        trainingTripCount: 0,
        usesPersonalHistory: false,
        usesStarterData: false,
      );
    }

    final modeHistory = history
        .where((trip) =>
            trip.transportMode == transportMode &&
            trip.isCompleted &&
            !trip.isStarterData &&
            trip.distanceKm > 0 &&
            trip.durationMinutes > 0 &&
            trip.distanceKm / (trip.durationMinutes / 60) <=
                _maximumPlausibleSpeed(transportMode))
        .toList();
    final starterHistory = history
        .where((trip) =>
            trip.transportMode == transportMode &&
            trip.isCompleted &&
            trip.isStarterData &&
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
              .clamp(minimumDuration,
                  minimumDuration > 240 ? minimumDuration : 240)
              .toInt(),
          trainingTripCount: recentDurations.length,
          usesPersonalHistory: true,
          usesStarterData: false,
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
          trainingTripCount: modeHistory.length,
          usesPersonalHistory: true,
          usesStarterData: false,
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
              .clamp(minimum, minimum > 240 ? minimum : 240)
              .toInt(),
          trainingTripCount: modeHistory.length,
          usesPersonalHistory: true,
          usesStarterData: false,
        );
      }
    }

    final bootstrapHistory = [...starterHistory, ...modeHistory];
    if (bootstrapHistory.length >= 2) {
      final bootstrapEstimate = _regressionEstimate(
        distanceKm: distanceKm,
        trips: bootstrapHistory,
        transportMode: transportMode,
      );
      if (bootstrapEstimate != null) {
        return EtaEstimate(
          minutes: bootstrapEstimate,
          trainingTripCount: bootstrapHistory.length,
          usesPersonalHistory: false,
          usesStarterData: true,
        );
      }
      final medianSpeed = _median(bootstrapHistory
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
              .clamp(minimum, minimum > 240 ? minimum : 240)
              .toInt(),
          trainingTripCount: bootstrapHistory.length,
          usesPersonalHistory: false,
          usesStarterData: true,
        );
      }
    }

    final speedKmH = switch (transportMode) {
      TransportMode.metro => 32.0,
      TransportMode.microbus => 22.0,
      TransportMode.bus => 20.0,
      TransportMode.tram => 18.0,
      TransportMode.train => 50.0,
      TransportMode.other => 25.0,
    };
    return EtaEstimate(
      minutes: (distanceKm / speedKmH * 60).round().clamp(5, 180),
      trainingTripCount: 0,
      usesPersonalHistory: false,
      usesStarterData: false,
    );
  }

  /// ML model served locally by the FastAPI service in ml_api/. Falls back to
  /// the on-device estimate when the API is unreachable.
  static const String _mlApiBaseUrl = 'http://192.168.1.5:8000';

  static Future<EtaEstimate> estimateWithMl({
    required double distanceKm,
    required List<TripModel> history,
    TransportMode transportMode = TransportMode.bus,
    LatLng? startLocation,
    LatLng? destinationLocation,
  }) async {
    try {
      final now = DateTime.now();
      final uri = Uri.parse('$_mlApiBaseUrl/predict').replace(queryParameters: {
        'distance_km': distanceKm.toString(),
        'hour': now.hour.toString(),
        'day_of_week': (now.weekday - 1).toString(),
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final minutes = (data['duration_minutes'] as num).round();
        if (minutes > 0) {
          return EtaEstimate(
            minutes: minutes,
            trainingTripCount: 0,
            usesPersonalHistory: false,
            usesStarterData: false,
          );
        }
      }
    } catch (_) {
      // API offline or slow: fall back to the on-device estimate.
    }
    return estimate(
      distanceKm: distanceKm,
      history: history,
      transportMode: transportMode,
      startLocation: startLocation,
      destinationLocation: destinationLocation,
    );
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
        .clamp(minimumDuration, minimumDuration > 240 ? minimumDuration : 240)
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

  static double _maximumPlausibleSpeed(TransportMode mode) => switch (mode) {
        TransportMode.metro => 120,
        TransportMode.microbus => 100,
        TransportMode.bus => 100,
        TransportMode.tram => 70,
        TransportMode.train => 180,
        TransportMode.other => 120,
      };
}

class TripRepository extends ChangeNotifier {
  final List<TripModel> _trips = [];
  TripModel? _activeTrip;
  StreamSubscription<Position>? _positionSubscription;
  bool _alertTriggered = false;
  bool _hasAlertedForActiveTrip = false;
  DateTime? _alertSnoozedUntil;
  LatLng? _currentPosition;
  double? _currentSpeedMps;
  TripModel? _lastCompletedTrip;
  DateTime? _tripStartedAt;

  List<TripModel> get trips => List.unmodifiable(_trips);
  TripModel? get activeTrip => _activeTrip;
  bool get hasActiveTrip => _activeTrip != null;
  bool get alertTriggered => _alertTriggered;
  TripModel? get lastCompletedTrip => _lastCompletedTrip;
  LatLng? get currentPosition => _currentPosition;

  /// Latest GPS speed in meters/second while tracking (0 when unavailable).
  double? get currentSpeedMps => _currentSpeedMps;

  /// Straight-line distance from the current position to the destination.
  double? get remainingDistanceMeters {
    final trip = _activeTrip;
    final position = _currentPosition;
    if (trip == null || position == null) return null;
    return Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      trip.destinationLocation.latitude,
      trip.destinationLocation.longitude,
    );
  }

  Future<bool> startTrip(TripModel trip) async {
    final hasPermission = await LocationService.checkPermissions();
    if (!hasPermission) return false;

    await _positionSubscription?.cancel();
    _activeTrip = trip;
    _tripStartedAt = DateTime.now();
    _currentPosition = trip.startLocation;
    _alertTriggered = false;
    _hasAlertedForActiveTrip = false;
    _alertSnoozedUntil = null;
    notifyListeners();

    _positionSubscription = LocationService.getPositionStream().listen((pos) {
      if (_activeTrip == null) return;
      _currentPosition = LatLng(pos.latitude, pos.longitude);
      _currentSpeedMps = pos.speed.isFinite && pos.speed > 0 ? pos.speed : 0.0;

      final snoozed = _alertSnoozedUntil != null &&
          DateTime.now().isBefore(_alertSnoozedUntil!);

      // نوصّل الموقع لخدمة التنبيه (هي اللي بتطلع الإشعار). مش بنوصله وقت الـ snooze.
      if (!snoozed) GeofenceService.instance.handlePosition(pos);

      double distanceInMeters = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        _activeTrip!.destinationLocation.latitude,
        _activeTrip!.destinationLocation.longitude,
      );

      // الإشعار بيطلع من GeofenceService بس. هنا بنشغل الصوت والاهتزاز مرة
      // واحدة ونرفع العلم اللي بيفتح شاشة التنبيه.
      if (distanceInMeters <= _activeTrip!.alertRadiusMeters &&
          !_hasAlertedForActiveTrip &&
          !snoozed) {
        _alertTriggered = true;
        _hasAlertedForActiveTrip = true;
        unawaited(AlarmService.startAlarm(
            sound: trip.alertSound, vibration: trip.alertVibration));
        notifyListeners();
      }
      notifyListeners();
    }, onError: (Object error) {
      debugPrint('Location tracking stream failed (${error.runtimeType}).');
    });
    return true;
  }

  void dismissAlert() {
    _alertTriggered = false;
    notifyListeners();
  }

  /// Silences the alert for 2 minutes, then lets the geofence fire again.
  void snoozeAlert() {
    _alertTriggered = false;
    _hasAlertedForActiveTrip = false;
    _alertSnoozedUntil = DateTime.now().add(const Duration(minutes: 2));
    // نجهّز خدمة التنبيه عشان تطلع الإشعار تاني بعد الـ snooze.
    GeofenceService.instance.rearm();
    notifyListeners();
  }

  Future<void> endTrip() async {
    final trip = _activeTrip;
    if (trip != null) {
      final elapsed = _tripStartedAt == null
          ? trip.durationMinutes
          : DateTime.now().difference(_tripStartedAt!).inMinutes;
      final completedTrip = TripModel(
        id: trip.id,
        title: trip.title,
        startLocationName: trip.startLocationName,
        destinationName: trip.destinationName,
        startLocation: trip.startLocation,
        destinationLocation: trip.destinationLocation,
        alertRadiusMeters: trip.alertRadiusMeters,
        dateTime: trip.dateTime,
        durationMinutes: TripModel.realisticDurationMinutes(
          durationMinutes: elapsed > 0 ? elapsed : 1,
          distanceKm: trip.distanceKm,
          transportMode: trip.transportMode,
        ),
        distanceKm: trip.distanceKm,
        isCompleted: true,
        transportMode: trip.transportMode,
        alertSound: trip.alertSound,
        alertVibration: trip.alertVibration,
      );
      _trips.insert(0, completedTrip);
      _lastCompletedTrip = completedTrip;
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        try {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .collection('trips')
              .doc(trip.id)
              .set({
            // merge: true so the completed trip is saved even if the
            // start-of-trip write failed.
            'id': trip.id,
            'title': trip.title,
            'startLocationName': trip.startLocationName,
            'destinationName': trip.destinationName,
            'transportMode': trip.transportMode.name,
            'startLatitude': trip.startLocation.latitude,
            'startLongitude': trip.startLocation.longitude,
            'destLatitude': trip.destinationLocation.latitude,
            'destLongitude': trip.destinationLocation.longitude,
            'alertRadiusMeters': trip.alertRadiusMeters,
            'dateTime': Timestamp.fromDate(trip.dateTime),
            'distanceKm': trip.distanceKm,
            'alertSound': trip.alertSound,
            'alertVibration': trip.alertVibration,
            // predictedMinutes = the ETA shown at trip start (ML or fallback).
            // durationMinutes = the measured trip time.
            'predictedMinutes': trip.durationMinutes,
            'isCompleted': true,
            'status': 'completed',
            'durationMinutes': completedTrip.durationMinutes,
            'endedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (error) {
          debugPrint('Trip completion write failed (${error.runtimeType}).');
        }
      }
      _activeTrip = null;
      _tripStartedAt = null;
      _currentPosition = null;
      _currentSpeedMps = null;
      unawaited(UserPrefsService.logEvent(
        type: 'trip_completed',
        title: 'Trip completed',
        body: '${trip.startLocationName} → ${trip.destinationName}',
      ));
    }
    _alertTriggered = false;
    _alertSnoozedUntil = null;
    await GeofenceService.instance.stop();
    await AlarmService.stopAlarm();
    await _positionSubscription?.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    _activeTrip = null;
    final subscription = _positionSubscription;
    if (subscription != null) unawaited(subscription.cancel());
    unawaited(GeofenceService.instance.stop());
    unawaited(AlarmService.stopAlarm());
    super.dispose();
  }
}
