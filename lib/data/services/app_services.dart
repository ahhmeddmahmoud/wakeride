import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/trip_model.dart';
import 'alarm_service.dart';
import 'user_prefs_service.dart';
import 'alarm_rules.dart';
import 'geofence_service.dart';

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

class NotificationService {
  /// The one shared notification plugin instance for the whole app.
  static final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();

  /// The one notification channel used for destination alarms.
  static const String alarmChannelId = 'wakeride_alarm';

  static bool _initialized = false;

  /// True while the wake-up screen is showing (the screen sets it itself), so
  /// tapping the notification does not open a second screen on top of it.
  static bool alertScreenOpen = false;

  /// The alert type of the running trip (set by TripRepository).
  static bool tripSound = true;
  static bool tripVibration = true;

  static Future<void> initialize() async {
    if (_initialized) return;
    const androidSettings =
        AndroidInitializationSettings('ic_notification');
    const settings = InitializationSettings(android: androidSettings);
    await plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == 'wakeup' && !alertScreenOpen) {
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

  /// Android 14+ may not let the alarm open over the lock screen until the
  /// user allows it. This opens that settings page, the first time only.
  static Future<void> requestFullScreenIntentOnce() async {
    const askedKey = 'asked_full_screen_intent';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(askedKey) ?? false) return;
    final androidPlugin = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestFullScreenIntentPermission();
    await prefs.setBool(askedKey, true);
  }

  /// Shows the destination alarm notification (full screen, ongoing).
  static Future<void> showAlarmNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    final switches = await UserPrefsService.alarmSwitches();
    final sound = tripSound && switches.sound;
    final vibration = tripVibration && switches.vibration;
    // Android 8+ takes sound and vibration from the channel, not from the
    // single notification, so each combination needs its own channel.
    final suffix = sound && vibration
        ? ''
        : sound
            ? '_sound'
            : vibration
                ? '_vibration'
                : '_quiet';
    final details = AndroidNotificationDetails(
      '$alarmChannelId$suffix',
      'WakeRide Alarm${suffix.replaceAll('_', ' ')}',
      channelDescription: 'Wakes you before your stop',
      importance: Importance.max,
      priority: Priority.high,
      playSound: sound,
      enableVibration: vibration,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      ongoing: true,
      autoCancel: true,
    );
    await plugin.show(
      id,
      title,
      body,
      NotificationDetails(android: details),
      payload: payload,
    );
  }

  static Future<void> cancel(int id) => plugin.cancel(id);
}

class EtaEstimate {
  const EtaEstimate({
    required this.minutes,
    required this.usesPersonalHistory,
  });
  final int minutes;
  final bool usesPersonalHistory;
}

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

class TripRepository extends ChangeNotifier {
  final List<TripModel> _trips = [];
  TripModel? _activeTrip;
  StreamSubscription<Position>? _positionSubscription;
  bool _alertTriggered = false;
  bool _hasAlertedForActiveTrip = false;
  DateTime? _alertSnoozedUntil;
  // The second ring near the stop happens at most once per trip.
  bool _finalRingDone = false;
  LatLng? _currentPosition;
  double? _currentSpeedMps;
  TripModel? _lastCompletedTrip;
  DateTime? _tripStartedAt;
  DateTime? _lastPositionAt;
  Timer? _gpsWatchdog;
  bool _gpsLost = false;
  bool _gpsPollInFlight = false;
  bool _startFixChecked = false;
  bool _startedFromGps = false;

  List<TripModel> get trips => List.unmodifiable(_trips);
  TripModel? get activeTrip => _activeTrip;
  bool get hasActiveTrip => _activeTrip != null;
  bool get alertTriggered => _alertTriggered;
  TripModel? get lastCompletedTrip => _lastCompletedTrip;
  LatLng? get currentPosition => _currentPosition;

  /// Latest GPS speed in meters/second while tracking (0 when unavailable).
  double? get currentSpeedMps => _currentSpeedMps;

  /// True when no GPS position has arrived for a while (tunnel, weak signal).
  bool get gpsLost => _gpsLost;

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

  /// A fix is usable for the alarm only if it is at least as accurate as
  /// the alert radius. A weaker one counts as "no signal", so that the
  /// time-based fallback can take over.
  bool _isUsableFix(TripModel trip, Position pos) =>
      AlarmRules.isUsableFix(
        accuracyMeters: pos.accuracy,
        radiusMeters: trip.alertRadiusMeters,
        speedMps: pos.speed,
      );

  // Rings again after a snooze, wherever the phone is by then.
  Timer? _snoozeTimer;

  static const _activeTripKey = 'active_trip';

  /// A stored trip older than this is stale and is not brought back.
  static const _maxTripAge = Duration(hours: 12);

  Future<void> _saveActiveTrip() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Read the state after the await: the trip may have ended meanwhile.
      final trip = _activeTrip;
      final startedAt = _tripStartedAt;
      if (trip == null || startedAt == null) return;
      await prefs.setString(
          _activeTripKey,
          jsonEncode({
            'uid': FirebaseAuth.instance.currentUser?.uid,
            'startedAt': startedAt.toIso8601String(),
            'startedFromGps': _startFixChecked ? _startedFromGps : null,
            'trip': trip.toJson(),
          }));
    } catch (error) {
      debugPrint('Could not save the active trip (${error.runtimeType}).');
    }
  }

  Future<void> _clearActiveTrip() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_activeTripKey);
    } catch (error) {
      debugPrint('Could not clear the active trip (${error.runtimeType}).');
    }
  }

  /// Resumes tracking a trip that was running when the app was closed.
  /// Call once at app start.
  Future<void> restoreActiveTrip() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_activeTripKey);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      // Wait for Firebase to restore the signed-in user.
      final user = await FirebaseAuth.instance.authStateChanges().first;
      final startedAt = DateTime.parse(data['startedAt'] as String);
      if (user?.uid != data['uid'] ||
          DateTime.now().difference(startedAt) > _maxTripAge) {
        await _clearActiveTrip();
        return;
      }
      if (_activeTrip != null) return;
      final trip = TripModel.fromJson(data['trip'] as Map<String, dynamic>);
      final resumed = await startTrip(trip,
          startedAt: startedAt,
          startedFromGps: data['startedFromGps'] as bool?);
      // Not resumed (location off or denied): keep it for the next launch.
      if (!resumed) return;
      await GeofenceService.instance.start(
        lat: trip.destinationLocation.latitude,
        lng: trip.destinationLocation.longitude,
        name: trip.destinationName,
        radiusMeters: trip.alertRadiusMeters,
      );
    } catch (error) {
      debugPrint('Could not restore the active trip (${error.runtimeType}).');
    }
  }

  Future<bool> startTrip(TripModel trip,
      {DateTime? startedAt, bool? startedFromGps}) async {
    final hasPermission = await LocationService.checkPermissions();
    if (!hasPermission) return false;

    await _positionSubscription?.cancel();
    _activeTrip = trip;
    NotificationService.tripSound = trip.alertSound;
    NotificationService.tripVibration = trip.alertVibration;
    _tripStartedAt = startedAt ?? DateTime.now();
    // No position until the first real GPS fix: a picked start point is not
    // where the phone is, so it must not feed "remaining distance".
    _currentPosition = null;
    // On resume, keep what the first fix said before the app closed.
    _startFixChecked = startedFromGps != null;
    _startedFromGps = startedFromGps ?? false;
    _alertTriggered = false;
    _hasAlertedForActiveTrip = false;
    _alertSnoozedUntil = null;
    _finalRingDone = false;
    _snoozeTimer?.cancel();
    _lastPositionAt = DateTime.now();
    _gpsLost = false;
    unawaited(_saveActiveTrip());
    notifyListeners();

    // GPS watchdog: every 15 seconds it checks that location updates are still
    // arriving. If 60 seconds pass without one, the signal is treated as lost
    // (tunnel, weak network).
    _gpsWatchdog?.cancel();
    _gpsWatchdog = Timer.periodic(const Duration(seconds: 15), (_) async {
      final trip = _activeTrip;
      if (trip == null || _gpsPollInFlight) return;
      // Ask for a fix only when the stream has been quiet, to save battery.
      // The GPS-lost check below still runs on every tick.
      final quietSince = _lastPositionAt;
      if (quietSince == null ||
          DateTime.now().difference(quietSince) >=
              const Duration(seconds: 30)) {
        _gpsPollInFlight = true;
        try {
          // The watchdog requests the position itself every 15 seconds instead
          // of only waiting for stream updates. That tells "standing still"
          // (GPS works but no 10 m of movement) from a real signal loss.
          final pos = await LocationService.getCurrentPosition();
          if (_activeTrip == null) return;
          if (pos != null) {
            if (_isUsableFix(trip, pos)) _lastPositionAt = DateTime.now();
            _currentPosition = LatLng(pos.latitude, pos.longitude);
            _noteStartFix(trip, pos);
            _currentSpeedMps =
                pos.speed.isFinite && pos.speed > 0 ? pos.speed : 0.0;
            // Inside the radius (for example after a snooze) the stream sends
            // no update, so the watchdog is the one that checks and rings.
            _checkAlert(pos);
          }
        } finally {
          _gpsPollInFlight = false;
        }
      }
      final last = _lastPositionAt;
      final lost = last == null ||
          DateTime.now().difference(last) > const Duration(seconds: 60);
      if (lost != _gpsLost) {
        _gpsLost = lost;
        notifyListeners();
      }

      // Fallback when the signal is lost: work out the remaining time from the
      // trip estimate, converting the alert distance (meters) to seconds at the
      // trip's average speed. Below that remaining time, ring the same normal
      // alarm.
      if (lost && !_hasAlertedForActiveTrip) {
        final snoozed = _alertSnoozedUntil != null &&
            DateTime.now().isBefore(_alertSnoozedUntil!);
        final startedAt = _tripStartedAt;
        if (!snoozed && startedAt != null) {
          if (AlarmRules.shouldRingByTime(
            elapsedSec: DateTime.now().difference(startedAt).inSeconds,
            durationMinutes: trip.durationMinutes,
            distanceKm: trip.distanceKm,
            radiusMeters: trip.alertRadiusMeters,
          )) {
            _alertTriggered = true;
            _hasAlertedForActiveTrip = true;
            unawaited(_startAlarm(trip));
            _showRepoAlarmNotification(
                trip, 'GPS signal is weak and you should be arriving soon.');
            notifyListeners();
          }
        }
      }
    });

    _positionSubscription = LocationService.getPositionStream().listen((pos) {
      final active = _activeTrip;
      if (active == null) return;
      _currentPosition = LatLng(pos.latitude, pos.longitude);
      _noteStartFix(active, pos);
      _currentSpeedMps = pos.speed.isFinite && pos.speed > 0 ? pos.speed : 0.0;
      if (_isUsableFix(active, pos)) {
        _lastPositionAt = DateTime.now();
        if (_gpsLost) {
          _gpsLost = false;
          notifyListeners();
        }
      }

      // The watchdog calls the same check (see _checkAlert).
      _checkAlert(pos);
      notifyListeners();
    }, onError: (Object error) {
      debugPrint('Location tracking stream failed (${error.runtimeType}).');
    });
    return true;
  }

  /// On the first real GPS fix of a trip, remember whether the phone was
  /// actually at the trip's start point (within 500 m). Trips that were not
  /// are kept, but never used to learn trip times.
  void _noteStartFix(TripModel trip, Position pos) {
    if (_startFixChecked) return;
    _startFixChecked = true;
    _startedFromGps = Geolocator.distanceBetween(
          pos.latitude,
          pos.longitude,
          trip.startLocation.latitude,
          trip.startLocation.longitude,
        ) <=
        500;
    unawaited(_saveActiveTrip());
  }

  /// Checks a new position: passes it to the alert service and, once inside the
  /// radius, rings the alarm a single time. Called from the stream and from the
  /// watchdog. The watchdog matters because the stream only sends an update
  /// after 10 m of movement, so standing inside the radius after a snooze would
  /// never ring again.
  void _checkAlert(Position pos) {
    final trip = _activeTrip;
    if (trip == null) return;

    final distanceInMeters = Geolocator.distanceBetween(
      pos.latitude,
      pos.longitude,
      trip.destinationLocation.latitude,
      trip.destinationLocation.longitude,
    );
    final finalZone =
        AlarmRules.finalZoneMeters(trip.alertRadiusMeters, pos.speed);
    final inFinalZone =
        distanceInMeters <= finalZone && pos.accuracy <= finalZone;

    // Last call: ring again close to the stop, even if the first alarm was
    // stopped or snoozed. A rider who fell asleep again still gets woken.
    if (_hasAlertedForActiveTrip && !_finalRingDone && inFinalZone) {
      _finalRingDone = true;
      // Still ringing: nothing to add.
      if (_alertTriggered) return;
      _snoozeTimer?.cancel();
      _alertSnoozedUntil = null;
      _alertTriggered = true;
      unawaited(_startAlarm(trip));
      _showRepoAlarmNotification(trip,
          'Last call: your stop is ${distanceInMeters.round()} m away.');
      notifyListeners();
      return;
    }

    final snoozed = _alertSnoozedUntil != null &&
        DateTime.now().isBefore(_alertSnoozedUntil!);
    if (snoozed) return;

    // The effective radius grows with speed (see
    // GeofenceService.effectiveRadius) so fast vehicles do not skip past the
    // circle between two readings.
    final radius = GeofenceService.effectiveRadius(
        trip.alertRadiusMeters, pos.speed);

    // A reading less accurate than the radius is meaningless (buildings,
    // tunnels...), so wait for a better one instead of ringing by mistake. Same
    // filter as in GeofenceService.
    if (pos.accuracy > radius) return;

    // The notification is posted by GeofenceService.
    GeofenceService.instance.handlePosition(pos);

    // Here we start sound and vibration once and raise the flag that opens the
    // wake-up screen.
    if (distanceInMeters <= radius && !_hasAlertedForActiveTrip) {
      _alertTriggered = true;
      _hasAlertedForActiveTrip = true;
      // Already this close: the first ring is the last call too.
      _finalRingDone = inFinalZone;
      unawaited(_startAlarm(trip));
      notifyListeners();
    }
  }

  /// Removes a trip from the in-memory list (used when a trip is deleted from
  /// the history), so it stops feeding the ETA estimate in this session.
  void removeTrip(String id) {
    _trips.removeWhere((trip) => trip.id == id);
    notifyListeners();
  }

  void dismissAlert() {
    _alertTriggered = false;
    // The user is awake: drop any pending snooze.
    _snoozeTimer?.cancel();
    _alertSnoozedUntil = null;
    // Remove the ongoing alert notification so it does not stay stuck after the
    // user is awake.
    unawaited(NotificationService.cancel(1));
    notifyListeners();
  }

  /// 2 minutes, or 30 seconds when the stop is already very close: a bus
  /// covers more than a kilometre in 2 minutes.
  Duration get snoozeDuration {
    final trip = _activeTrip;
    final remaining = remainingDistanceMeters;
    final near = trip != null &&
        remaining != null &&
        remaining <=
            AlarmRules.finalZoneMeters(
                trip.alertRadiusMeters, currentSpeedMps ?? 0);
    return near ? const Duration(seconds: 30) : const Duration(minutes: 2);
  }

  /// Silences the alert for [snoozeDuration], then rings again. It rings
  /// sooner if the phone gets close to the stop (see _checkAlert).
  ///
  /// _hasAlertedForActiveTrip is left as it is: after a real alert it stays
  /// true, and after "Test Alert" the real alarm can still fire later.
  void snoozeAlert() {
    final snooze = snoozeDuration;
    _alertTriggered = false;
    _alertSnoozedUntil = DateTime.now().add(snooze);
    _snoozeTimer?.cancel();
    _snoozeTimer = Timer(snooze, _ringAfterSnooze);
    unawaited(NotificationService.cancel(1));
    notifyListeners();
  }

  void _ringAfterSnooze() {
    final trip = _activeTrip;
    if (trip == null) return;
    _alertSnoozedUntil = null;
    _alertTriggered = true;
    unawaited(_startAlarm(trip));
    _showRepoAlarmNotification(trip, 'Snooze is over. Check where you are.');
    notifyListeners();
  }

  /// Starts the alarm with the trip's alert type AND the master switches in
  /// Notification Settings.
  Future<void> _startAlarm(TripModel trip) async {
    final switches = await UserPrefsService.alarmSwitches();
    // The trip may have been ended or the alert dismissed meanwhile.
    if (_activeTrip?.id != trip.id || !_alertTriggered) return;
    await AlarmService.startAlarm(
      sound: trip.alertSound && switches.sound,
      vibration: trip.alertVibration && switches.vibration,
    );
  }

  void _showRepoAlarmNotification(TripModel trip, String body) {
    unawaited(NotificationService.showAlarmNotification(
      id: 1,
      title: 'Wake up! ${trip.destinationName}',
      body: body,
      payload: 'wakeup',
    ).catchError((Object e) {
      debugPrint('Alarm notification failed (${e.runtimeType}).');
    }));
  }

  /// [arrived] is false when the person ended the trip before reaching the
  /// alert zone: the trip stays in the history as "ended early" but is not
  /// used to learn trip times.
  Future<void> endTrip({bool arrived = true}) async {
    // Read everything about the trip, then clear the state before the first
    // await, so a second call cannot finish the same trip twice.
    final trip = _activeTrip;
    final startedAt = _tripStartedAt;
    final startedFromGps = _startedFromGps;
    _activeTrip = null;
    _tripStartedAt = null;
    _currentPosition = null;
    _currentSpeedMps = null;
    _alertTriggered = false;
    _alertSnoozedUntil = null;
    _snoozeTimer?.cancel();
    _snoozeTimer = null;
    unawaited(_clearActiveTrip());
    _gpsWatchdog?.cancel();
    _gpsWatchdog = null;
    _gpsLost = false;
    _lastPositionAt = null;

    // Stop tracking and sound first. Nothing here may wait for the network.
    await GeofenceService.instance.stop();
    await AlarmService.stopAlarm();
    await _positionSubscription?.cancel();

    if (trip != null) {
      final elapsed = startedAt == null
          ? trip.durationMinutes
          : DateTime.now().difference(startedAt).inMinutes;
      final completedTrip = TripModel(
        id: trip.id,
        title: trip.title,
        startLocationName: trip.startLocationName,
        destinationName: trip.destinationName,
        startLocation: trip.startLocation,
        destinationLocation: trip.destinationLocation,
        alertRadiusMeters: trip.alertRadiusMeters,
        dateTime: trip.dateTime,
        // Record what really happened, even a 2-minute test. Plausibility
        // is enforced when LEARNING from history (see _maximumPlausibleSpeed),
        // not by inflating the stored trip.
        durationMinutes: (elapsed > 0 ? elapsed : 1).clamp(1, 1440).toInt(),
        distanceKm: trip.distanceKm,
        isCompleted: arrived,
        endedEarly: !arrived,
        startedFromGps: startedFromGps,
        roadDistanceKm: trip.roadDistanceKm,
        transportMode: trip.transportMode,
        alertSound: trip.alertSound,
        alertVibration: trip.alertVibration,
      );
      _trips.insert(0, completedTrip);
      _lastCompletedTrip = completedTrip;
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        // Not awaited: offline, this Future completes only after the server
        // answers. Firestore queues the write and sends it later.
        unawaited(FirebaseFirestore.instance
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
          'isCompleted': arrived,
          'status': arrived ? 'completed' : 'ended_early',
          'startedFromGps': startedFromGps,
          'durationMinutes': completedTrip.durationMinutes,
          'endedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).catchError((Object error) {
          debugPrint('Trip completion write failed (${error.runtimeType}).');
        }));
      }
      unawaited(UserPrefsService.logEvent(
        type: 'trip_completed',
        title: arrived ? 'Trip completed' : 'Trip ended early',
        body: '${trip.startLocationName} → ${trip.destinationName}',
      ));
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _activeTrip = null;
    _snoozeTimer?.cancel();
    _gpsWatchdog?.cancel();
    final subscription = _positionSubscription;
    if (subscription != null) unawaited(subscription.cancel());
    unawaited(GeofenceService.instance.stop());
    unawaited(AlarmService.stopAlarm());
    super.dispose();
  }
}