import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:latlong2/latlong.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/app_services.dart';
import '../plan_trip/plan_trip_screen.dart';
import '../plan_trip/trip_setup_screen.dart';

class SavedTripsScreen extends StatefulWidget {
  const SavedTripsScreen({super.key});

  @override
  State<SavedTripsScreen> createState() => _SavedTripsScreenState();
}

class _SavedTripsScreenState extends State<SavedTripsScreen> {
  // Pin badge colors cycle per card, like the mockup.
  static const _pinColors = [
    AppColors.pinOrange,
    AppColors.alertRed,
    AppColors.primary,
    AppColors.pinGreen,
  ];

  // The stream lives in a field so rebuilds (like a dark-mode toggle)
  // do not restart the Firestore listener and flicker the spinner.
  Stream<QuerySnapshot<Map<String, dynamic>>>? _tripsStream;
  String? _streamUid;

  Stream<QuerySnapshot<Map<String, dynamic>>>? get _stream {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    // Rebuild only when the signed-in user actually changes.
    if (_tripsStream == null || _streamUid != user.uid) {
      _streamUid = user.uid;
      // No orderBy here on purpose: Firestore hides documents whose
      // savedAt is missing or still pending (serverTimestamp). Sorting
      // happens client-side in the builder so every trip stays visible.
      _tripsStream = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('savedTrips')
          .snapshots();
    }
    return _tripsStream;
  }

  int _savedAtMillis(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final value = doc.data()['savedAt'];
    return value is Timestamp ? value.millisecondsSinceEpoch : 0;
  }

  Future<void> _delete(BuildContext context, String id) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('savedTrips')
          .doc(id)
          .delete();
      messenger.showSnackBar(
        const SnackBar(content: Text('Saved trip removed')),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
              'Could not remove the saved trip. Check your connection and try again.'),
        ),
      );
    }
  }

  Future<void> _playSavedTrip(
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
            if (gapMeters > 2000) {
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
      // Older saved trips without coordinates open in Plan Trip, which
      // fills in the saved name, transport mode and radius itself.
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PlanTripScreen(savedRoute: data),
        ),
      );
    }
  }

  Widget _savedTripCard(BuildContext context, int index,
      QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final start = data['startLocationName'] as String? ?? 'Starting point';
    final destination = data['destinationName'] as String? ?? 'Destination';
    final subtitle = data['transportModeLabel'] as String? ??
        data['transportMode'] as String? ??
        'Route';
    final pinColor = _pinColors[index % _pinColors.length];

    // The whole card replays the trip; the play icon is a visual hint.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _playSavedTrip(context, data),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: pinColor.withValues(alpha: 0.12),
                child:
                    Icon(Icons.location_on_rounded, color: pinColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$start → $destination',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.darkNavy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11, color: AppColors.secondaryText),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.primary,
                child: Icon(Icons.play_arrow_rounded,
                    color: Colors.white, size: 20),
              ),
              PopupMenuButton<String>(
                tooltip: 'Saved trip options',
                icon: Icon(Icons.more_vert_rounded,
                    size: 20, color: AppColors.secondaryText),
                onSelected: (value) {
                  if (value == 'remove') _delete(context, doc.id);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'remove', child: Text('Remove')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final user = FirebaseAuth.instance.currentUser;
    final stream = _stream;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header (mockup screen 9)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Row(
                children: [
                  // This screen is also a Home tab; only show the back
                  // arrow when there is a page to go back to.
                  if (Navigator.canPop(context)) ...[
                    GestureDetector(
                      onTap: () => Navigator.maybePop(context),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Icon(Icons.arrow_back_ios_new_rounded,
                            size: 18, color: AppColors.darkNavy),
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Text(
                      'Saved Trips',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.darkNavy,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        Navigator.pushNamed(context, '/select_destination'),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: user == null || stream == null
                  ? Center(
                      child: Text('Sign in to save and view your trips.',
                          style: TextStyle(color: AppColors.secondaryText)))
                  : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: stream,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return const Center(
                              child: Text('Could not load saved trips.'));
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                              child: CircularProgressIndicator());
                        }
                        // Newest first; trips whose savedAt has not been
                        // written yet sort last instead of disappearing.
                        final docs = snapshot.data!.docs.toList()
                          ..sort((a, b) =>
                              _savedAtMillis(b).compareTo(_savedAtMillis(a)));
                        if (docs.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.bookmark_border_rounded,
                                        size: 56,
                                        color: AppColors.secondaryText),
                                    const SizedBox(height: 12),
                                    Text('No saved trips yet',
                                        style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.darkNavy)),
                                    const SizedBox(height: 6),
                                    Text(
                                        'Save a route from Plan a Trip and it will appear here.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            color: AppColors.secondaryText)),
                                  ]),
                            ),
                          );
                        }
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                          itemCount: docs.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) =>
                              _savedTripCard(context, index, docs[index]),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
