import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/trip_model.dart';
import 'alarm_service.dart';
import 'user_prefs_service.dart';
import 'alarm_rules.dart';
import 'geofence_service.dart';
import 'location_service.dart';
import 'notification_service.dart';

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
