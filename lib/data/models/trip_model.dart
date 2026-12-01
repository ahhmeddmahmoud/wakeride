import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

enum TransportMode { metro, microbus, bus, tram, train, other }

extension TransportModeDetails on TransportMode {
  String get label => switch (this) {
        TransportMode.metro => 'Metro · مترو',
        TransportMode.microbus => 'Microbus · ميكروباص',
        TransportMode.bus => 'Bus · أتوبيس',
        TransportMode.tram => 'Tram · ترام',
        TransportMode.train => 'Train · قطار',
        TransportMode.other => 'Other · أخرى',
      };

  IconData get icon => switch (this) {
        TransportMode.metro => Icons.directions_subway_rounded,
        TransportMode.microbus => Icons.airport_shuttle_rounded,
        TransportMode.bus => Icons.directions_bus_rounded,
        TransportMode.tram => Icons.tram_rounded,
        TransportMode.train => Icons.train_rounded,
        TransportMode.other => Icons.alt_route_rounded,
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
      TransportMode.metro => 120.0,
      TransportMode.microbus => 100.0,
      TransportMode.bus => 100.0,
      TransportMode.tram => 70.0,
      TransportMode.train => 180.0,
      TransportMode.other => 120.0,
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
        'transportMode': transportMode.name,
        'alertSound': alertSound,
        'alertVibration': alertVibration,
      };

  static TransportMode transportModeFromValue(Object? value) {
    for (final mode in TransportMode.values) {
      if (mode.name == value) return mode;
    }
    return TransportMode.bus;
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
        transportMode: transportModeFromValue(json['transportMode']),
        alertSound: json['alertSound'] ?? true,
        alertVibration: json['alertVibration'] ?? true,
      );
}
