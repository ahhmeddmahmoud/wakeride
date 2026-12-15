import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/app_ui.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import 'trip_details_screen.dart';
import '../widgets/cached_stream_builder.dart';

class TripHistoryScreen extends StatelessWidget {
  const TripHistoryScreen({super.key});

  Widget _stat(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.secondaryText),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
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
        ),
        child: Row(
          children: [
            Icon(mode.icon, color: AppColors.primaryInk, size: 24),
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
                        TextStyle(fontSize: 12, color: AppColors.secondaryText),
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
                            color: AppColors.alert.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Ended early',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.alert,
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
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // History is a tab of the bottom bar, so there is nothing to go
            // back to: show the arrow only when the screen was pushed.
            Padding(
              padding: EdgeInsets.fromLTRB(
                  Navigator.canPop(context) ? 8 : 20, 8, 16, 0),
              child: AppBackHeader(
                title: 'Trip History',
                showBack: Navigator.canPop(context),
                trailing: IconButton(
                  tooltip: 'Trip insights',
                  onPressed: () =>
                      Navigator.pushNamed(context, '/trip_insights'),
                  constraints:
                      const BoxConstraints.tightFor(width: 48, height: 48),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.cardBg,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: Icon(Icons.bar_chart_rounded,
                      color: AppColors.primaryInk),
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
                        child: Text('Could not load your trips.'));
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
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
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
