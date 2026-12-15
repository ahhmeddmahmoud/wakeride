import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

enum TransportMode { microbus, bus }

extension TransportModeDetails on TransportMode {
  String get label => switch (this) {
        TransportMode.microbus => 'Microbus',
        TransportMode.bus => 'Bus',
      };

  IconData get icon => switch (this) {
        TransportMode.microbus => Icons.airport_shuttle_rounded,
        TransportMode.bus => Icons.directions_bus_rounded,
      };
}

class TripModel {
  final String id;
  final String title;
  final String startLocationName;
  final String destinationName;
  final LatLng startLocation;
  final LatLng destinationLocation;
  final double alertRadiusMeters;
  final DateTime dateTime;
  final int durationMinutes;
  final double distanceKm;
  final bool isCompleted;
  final bool isStarterData;

  /// True when the person ended the trip before reaching the alert zone. Kept
  /// in the history, but never used to learn trip times.
  final bool endedEarly;

  /// False when the trip start was picked by hand and the phone was not
  /// there when the trip began. Such trips have a distance that does not
  /// match the measured time, so they are not used to learn trip times.
  final bool startedFromGps;

  /// Road distance in km from the routing service, when it answered in time.
  /// [distanceKm] stays the straight-line distance so old and new trips are
  /// comparable; the ML model is trained on road distances.
  final double? roadDistanceKm;
  final TransportMode transportMode;

  // Alert preferences (step 6: Trip Setup alert type)
  final bool alertSound;
  final bool alertVibration;

  static int minimumPlausibleDurationMinutes(
    double distanceKm,
    TransportMode transportMode,
  ) {
    if (distanceKm <= 0) return 1;
    final maxSpeedKmH = switch (transportMode) {
      TransportMode.microbus => 100.0,
      TransportMode.bus => 100.0,
    };
    return (distanceKm / maxSpeedKmH * 60).ceil().clamp(1, 1440).toInt();
  }

  static int realisticDurationMinutes({
    required int durationMinutes,
    required double distanceKm,
    required TransportMode transportMode,
  }) =>
      durationMinutes
          .clamp(
            minimumPlausibleDurationMinutes(distanceKm, transportMode),
            1440,
          )
          .toInt();

  TripModel({
    required this.id,
    required this.title,
    required this.startLocationName,
    required this.destinationName,
    required this.startLocation,
    required this.destinationLocation,
    required this.alertRadiusMeters,
    required this.dateTime,
    required this.durationMinutes,
    required this.distanceKm,
    this.isCompleted = true,
    this.isStarterData = false,
    this.endedEarly = false,
    this.startedFromGps = true,
    this.roadDistanceKm,
    this.transportMode = TransportMode.bus,
    this.alertSound = true,
    this.alertVibration = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'startLocationName': startLocationName,
        'destinationName': destinationName,
        'startLat': startLocation.latitude,
        'startLng': startLocation.longitude,
        'destLat': destinationLocation.latitude,
        'destLng': destinationLocation.longitude,
        'alertRadiusMeters': alertRadiusMeters,
        'dateTime': dateTime.toIso8601String(),
        'durationMinutes': durationMinutes,
        'distanceKm': distanceKm,
        'isCompleted': isCompleted,
        'isStarterData': isStarterData,
        'endedEarly': endedEarly,
        'startedFromGps': startedFromGps,
        if (roadDistanceKm != null) 'roadDistanceKm': roadDistanceKm,
        'transportMode': transportMode.name,
        'alertSound': alertSound,
        'alertVibration': alertVibration,
      };

  static TransportMode transportModeFromValue(Object? value) {
    for (final mode in TransportMode.values) {
      if (mode.name == value) return mode;
    }
    // Old saved trips with a removed mode land here safely as bus.
    return TransportMode.bus;
  }

  /// The alert radius used when a trip does not carry one.
  static const double defaultAlertRadiusMeters = 500;

  /// A trip document from users/{uid}/trips. The one place that reads it, so
  /// no screen can forget a field that decides what the ETA learns from.
  /// Returns null when the document has no coordinates, so a trip is never
  /// placed at a made-up location.
  static TripModel? fromFirestore(String docId, Map<String, dynamic> data) {
    final startLat = (data['startLatitude'] as num?)?.toDouble();
    final startLng = (data['startLongitude'] as num?)?.toDouble();
    final destLat = (data['destLatitude'] as num?)?.toDouble();
    final destLng = (data['destLongitude'] as num?)?.toDouble();
    if (startLat == null ||
        startLng == null ||
        destLat == null ||
        destLng == null) {
      return null;
    }
    return TripModel(
      id: data['id'] ?? docId,
      title: data['title'] ?? '',
      startLocationName: data['startLocationName'] ?? '',
      destinationName: data['destinationName'] ?? '',
      startLocation: LatLng(startLat, startLng),
      destinationLocation: LatLng(destLat, destLng),
      transportMode: transportModeFromValue(data['transportMode']),
      alertRadiusMeters: (data['alertRadiusMeters'] as num?)?.toDouble() ??
          defaultAlertRadiusMeters,
      dateTime: (data['dateTime'] as Timestamp?)?.toDate() ?? DateTime.now(),
      durationMinutes: data['durationMinutes'] ?? 0,
      distanceKm: (data['distanceKm'] ?? 0.0).toDouble(),
      isCompleted: data['isCompleted'] ?? (data['status'] == 'completed'),
      isStarterData: data['source'] == 'starter',
      endedEarly: data['status'] == 'ended_early',
      startedFromGps: data['startedFromGps'] ?? true,
      roadDistanceKm: (data['roadDistanceKm'] as num?)?.toDouble(),
    );
  }

  factory TripModel.fromJson(Map<String, dynamic> json) => TripModel(
        id: json['id'],
        title: json['title'],
        startLocationName: json['startLocationName'],
        destinationName: json['destinationName'],
        startLocation: LatLng(json['startLat'], json['startLng']),
        destinationLocation: LatLng(json['destLat'], json['destLng']),
        alertRadiusMeters: (json['alertRadiusMeters'] as num).toDouble(),
        dateTime: DateTime.parse(json['dateTime']),
        durationMinutes: json['durationMinutes'],
        distanceKm: (json['distanceKm'] as num).toDouble(),
        isCompleted: json['isCompleted'] ?? true,
        isStarterData: json['isStarterData'] ?? false,
        endedEarly: json['endedEarly'] ?? false,
        startedFromGps: json['startedFromGps'] ?? true,
        roadDistanceKm: (json['roadDistanceKm'] as num?)?.toDouble(),
        transportMode: transportModeFromValue(json['transportMode']),
        alertSound: json['alertSound'] ?? true,
        alertVibration: json['alertVibration'] ?? true,
      );
}
