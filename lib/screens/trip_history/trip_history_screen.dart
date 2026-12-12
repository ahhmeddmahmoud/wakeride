import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import 'trip_details_screen.dart';
import '../widgets/cached_stream_builder.dart';

class TripHistoryScreen extends StatelessWidget {
  const TripHistoryScreen({super.key});

  // Same stronger border and background as the Home screen.
  Color get _strongBorder =>
      AppColors.isDarkMode ? AppColors.border : const Color(0xFFCDD1E0);

  // Pin colors cycle per card, like the mockup.
  static List<Color> get _pinColors => [
    AppColors.primaryInk,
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

  Widget _tripCard(BuildContext context, int index, Map<String, dynamic> data,
      String docId) {
    final DateTime? date = (data['dateTime'] as Timestamp?)?.toDate();
    final String formattedDate =
        date != null ? DateFormat('E, MMM d, yyyy').format(date) : 'N/A';
    final mode = TripModel.transportModeFromValue(data['transportMode']);
    final distanceKm = (data['distanceKm'] ?? 0.0).toDouble();
    final endedEarly = data['status'] == 'ended_early';
    final rawDuration = (data['durationMinutes'] ?? 0) as int;
    // An early-ended trip shows its real, short time; the plausibility
    // clamp would turn it into a made-up travel time.
    final durationMinutes = endedEarly
        ? rawDuration
        : TripModel.realisticDurationMinutes(
            durationMinutes: rawDuration,
            distanceKm: distanceKm,
            transportMode: mode,
          );
    final pinColor = _pinColors[index % _pinColors.length];
    final start = (data['startLocationName'] as String?)?.trim() ?? '';
    final destination = (data['destinationName'] as String?)?.trim() ?? '';
    final hasRoute = start.isNotEmpty && destination.isNotEmpty;
    final nameStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: AppColors.darkNavy,
    );

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => TripDetailsScreen(data: data, docId: docId)),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _strongBorder),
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
                  Row(
                    children: [
                      if (hasRoute) ...[
                        Flexible(
                          child: Text(start,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: nameStyle),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(Icons.arrow_forward_rounded,
                              size: 14, color: AppColors.secondaryText),
                        ),
                        Flexible(
                          child: Text(destination,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: nameStyle),
                        ),
                      ] else
                        Flexible(
                          child: Text(data['title'] ?? 'Trip',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: nameStyle),
                        ),

                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formattedDate,
                    style:
                        TextStyle(fontSize: 11, color: AppColors.secondaryText),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      _stat(Icons.route_rounded,
                          '${distanceKm.toStringAsFixed(1)} km'),
                      _stat(Icons.schedule_rounded, '$durationMinutes min'),
                      _stat(mode.icon, mode.label.split(' · ').first),
                      if (endedEarly)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.pinOrange.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'Ended early',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.pinOrange,
                            ),
                          ),
                        ),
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
      backgroundColor:
          AppColors.isDarkMode ? AppColors.background : Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: same top spacing (20) and height (40) as the Home header.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: [
                    // History is a tab of the bottom bar, so there is nothing to go
                    // back to: show the arrow only when the screen was pushed.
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
                    Text(
                      'Trip History',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppColors.darkNavy,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: CachedStreamBuilder<QuerySnapshot>(
                key: ValueKey(currentUser.uid),
                create: () => FirebaseFirestore.instance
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
                    return const Center(
                        child:
                            Text('Could not load your trips.'));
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
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final data = docs[index].data() as Map<String, dynamic>;
                      return _tripCard(context, index, data, docs[index].id);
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