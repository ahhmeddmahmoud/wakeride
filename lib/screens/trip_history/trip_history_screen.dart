import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import 'trip_details_screen.dart';

class TripHistoryScreen extends StatelessWidget {
  const TripHistoryScreen({super.key});

  // Pin colors cycle per card, like the mockup.
  static const _pinColors = [
    AppColors.primary,
    AppColors.pinOrange,
    AppColors.pinGreen,
    AppColors.alertRed,
  ];

  Widget _stat(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.secondaryText),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(fontSize: 11, color: AppColors.secondaryText),
        ),
      ],
    );
  }

  Widget _tripCard(BuildContext context, int index, Map<String, dynamic> data) {
    final DateTime? date = (data['dateTime'] as Timestamp?)?.toDate();
    final String formattedDate =
        date != null ? DateFormat('E, MMM d, yyyy').format(date) : 'N/A';
    final mode = TripModel.transportModeFromValue(data['transportMode']);
    final distanceKm = (data['distanceKm'] ?? 0.0).toDouble();
    final durationMinutes = TripModel.realisticDurationMinutes(
      durationMinutes: (data['durationMinutes'] ?? 0) as int,
      distanceKm: distanceKm,
      transportMode: mode,
    );
    final pinColor = _pinColors[index % _pinColors.length];

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => TripDetailsScreen(data: data)),
        );
      },
      child: Container(
      margin: const EdgeInsets.only(bottom: 12),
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
                  data['title'] ?? 'Trip',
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
                  formattedDate,
                  style: TextStyle(
                      fontSize: 11, color: AppColors.secondaryText),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _stat(Icons.route_rounded,
                        '${distanceKm.toStringAsFixed(1)} km'),
                    const SizedBox(width: 14),
                    _stat(Icons.schedule_rounded, '$durationMinutes min'),
                    const SizedBox(width: 14),
                    _stat(mode.icon, mode.label.split(' · ').first),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded,
              size: 20, color: AppColors.secondaryText),
        ],
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      return const Scaffold(
        body: Center(child: Text('Please log in to view trip history.')),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header (mockup screen 8)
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
                  Text(
                    'Trip History',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.darkNavy,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .doc(currentUser.uid)
                    .collection('trips')
                    .orderBy('dateTime', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    return Center(
                        child:
                            Text('Error loading history: ${snapshot.error}'));
                  }

                  final docs = (snapshot.data?.docs ?? [])
                      .where((doc) =>
                          (doc.data() as Map<String, dynamic>)['source'] !=
                          'starter')
                      .toList();

                  if (docs.isEmpty) {
                    return Center(
                      child: Text(
                        'No trips recorded yet.\nPlan a trip to see history here!',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.secondaryText),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final data =
                          docs[index].data() as Map<String, dynamic>;
                      return _tripCard(context, index, data);
                    },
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
