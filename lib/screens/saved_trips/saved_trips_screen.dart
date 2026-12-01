import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:latlong2/latlong.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../plan_trip/plan_trip_screen.dart';
import '../plan_trip/trip_setup_screen.dart';

class SavedTripsScreen extends StatelessWidget {
  const SavedTripsScreen({super.key});

  // Pin badge colors cycle per card, like the mockup.
  static const _pinColors = [
    AppColors.pinOrange,
    AppColors.alertRed,
    AppColors.primary,
    AppColors.pinGreen,
  ];

  Future<void> _delete(BuildContext context, String id) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('savedTrips')
        .doc(id)
        .delete();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved trip removed')),
      );
    }
  }

  void _playSavedTrip(BuildContext context, Map<String, dynamic> data) {
    final destination = data['destinationName'] as String? ?? 'Destination';
    final destLat = (data['destLatitude'] as num?)?.toDouble();
    final destLng = (data['destLongitude'] as num?)?.toDouble();

    if (destLat != null && destLng != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TripSetupScreen(
            destinationName: destination,
            destinationSubtitle: data['startLocationName'] as String?,
            destinationLocation: LatLng(destLat, destLng),
          ),
        ),
      );
    } else {
      // Older saved trips without coordinates still open in Plan Trip.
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

    return Container(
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
            child: Icon(Icons.location_on_rounded, color: pinColor, size: 20),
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
                  style:
                      TextStyle(fontSize: 11, color: AppColors.secondaryText),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _playSavedTrip(context, data),
            child: const CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.primary,
              child:
                  Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
            ),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final user = FirebaseAuth.instance.currentUser;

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
              child: user == null
                  ? const Center(
                      child: Text('Sign in to save and view your trips.'))
                  : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('users')
                          .doc(user.uid)
                          .collection('savedTrips')
                          .orderBy('savedAt', descending: true)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return const Center(
                              child: Text('Could not load saved trips.'));
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                              child: CircularProgressIndicator());
                        }
                        final docs = snapshot.data!.docs;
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
                                    const Text('No saved trips yet',
                                        style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600)),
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
