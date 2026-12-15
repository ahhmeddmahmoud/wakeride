import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/location_service.dart';
import '../plan_trip/select_destination_screen.dart';
import '../plan_trip/trip_setup_screen.dart';

/// Opens a saved trip. Used by both the Saved tab and the Home list, so the
/// two start a trip the same way.
Future<void> playSavedTrip(
  BuildContext context,
  Map<String, dynamic> data,
) async {
  final destination = data['destinationName'] as String? ?? 'Destination';
  final destLat = (data['destLatitude'] as num?)?.toDouble();
  final destLng = (data['destLongitude'] as num?)?.toDouble();
  final startLat = (data['startLatitude'] as num?)?.toDouble();
  final startLng = (data['startLongitude'] as num?)?.toDouble();

  if (destLat != null && destLng != null) {
    String? startName =
        (data['startLocationName'] as String?) ?? 'Saved start point';
    LatLng? startLocation = (startLat != null && startLng != null)
        ? LatLng(startLat, startLng)
        : null;

    // The saved start only makes sense when he is actually near it.
    // Replaying from somewhere else (mid-route, another city) would
    // measure the whole trip from the wrong origin, so fall back to
    // live GPS and tell him why.
    if (startLocation != null) {
      try {
        final position = await LocationService.getCurrentPosition()
            .timeout(const Duration(seconds: 3));
        if (position != null) {
          final gapMeters = Geolocator.distanceBetween(
            position.latitude,
            position.longitude,
            startLocation.latitude,
            startLocation.longitude,
          );
          // 500 m, the same limit the trip itself uses to decide whether it
          // started from the phone's real position (and so can be used to
          // learn trip times).
          if (gapMeters > 500) {
            startLocation = null; // Trip Setup falls back to live GPS.
            startName = null;
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                      'You are not near the saved start, so the trip will start from your current location.'),
                ),
              );
            }
          }
        }
      } catch (_) {
        // GPS unavailable or slow: keep the saved start pinned.
      }
    }
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TripSetupScreen(
          destinationName: destination,
          destinationLocation: LatLng(destLat, destLng),
          // Replay with the saved transport mode instead of always
          // falling back to the bus default.
          initialTransportMode:
              TripModel.transportModeFromValue(data['transportMode']),
          // Replay the saved alert radius and start point too; without
          // a saved start, Trip Setup falls back to the device GPS.
          initialRadiusMeters:
              (data['alertRadiusMeters'] as num?)?.toDouble(),
          initialStartName: startName,
          initialStartLocation: startLocation,
        ),
      ),
    );
  } else {
    // A very old saved trip has no coordinates: ask for the place again.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'This saved trip has no location. Pick the destination again.'),
      ),
    );
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SelectDestinationScreen()),
    );
  }
}