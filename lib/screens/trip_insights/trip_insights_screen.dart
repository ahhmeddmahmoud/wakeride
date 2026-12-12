import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import '../widgets/cached_stream_builder.dart';

class TripInsightsScreen extends StatelessWidget {
  const TripInsightsScreen({super.key});

  // حدود أوضح في الوضع الفاتح (زي باقي الشاشات)
  static Color get _strongBorder =>
      AppColors.isDarkMode ? AppColors.border : const Color(0xFFCDD1E0);

  static String _formatMinutes(int minutes) {
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '$hours h' : '$hours h $rest min';
  }

  Widget _header(BuildContext context) {
    // Header: نفس مقاسات باقي الشاشات (فوق 20، ارتفاع 40)
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            if (Navigator.canPop(context)) ...[
              GestureDetector(
                onTap: () => Navigator.maybePop(context),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _strongBorder),
                  ),
                  child: Icon(Icons.arrow_back_ios_new_rounded,
                      size: 18, color: AppColors.darkNavy),
                ),
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Text(
                'Trip Insights',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.darkNavy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard(String title, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _strongBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 12),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.darkNavy,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final user = FirebaseAuth.instance.currentUser;
    // أبيض نقي في الوضع الفاتح (زي باقي الشاشات)، ومن الـ theme في الداكن
    final pageBackground =
        AppColors.isDarkMode ? AppColors.background : Colors.white;

    if (user == null) {
      return Scaffold(
        backgroundColor: pageBackground,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(context),
              Expanded(
                child: Center(
                  child: Text('Please log in to view trip insights.',
                      style: TextStyle(color: AppColors.secondaryText)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: pageBackground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _header(context),
            Expanded(
              child: CachedStreamBuilder<QuerySnapshot>(
                key: ValueKey(user.uid),
                create: () => FirebaseFirestore.instance
                    .collection('users')
                    .doc(user.uid)
                    .collection('trips')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('Could not load your trips.',
                          style: TextStyle(color: AppColors.secondaryText)),
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  // الأرقام بتعدّ الرحلات اللي وصلت فعلاً بس. الرحلة اللي
                  // اتنهت بدري ليها عدّاد لوحدها، وبيانات الـ starter
                  // والرحلات اللي لسه شغالة ما بتتحسبش.
                  var completedTrips = 0;
                  var endedEarlyTrips = 0;
                  var totalKm = 0.0;
                  var totalMins = 0;

                  for (final doc
                      in snapshot.data?.docs ?? <QueryDocumentSnapshot>[]) {
                    final data = doc.data() as Map<String, dynamic>;
                    if (data['source'] == 'starter') continue;
                    if (data['status'] == 'ended_early') {
                      endedEarlyTrips++;
                      continue;
                    }
                    if (data['isCompleted'] != true) continue;

                    completedTrips++;
                    final distanceKm =
                        (data['distanceKm'] as num?)?.toDouble() ?? 0.0;
                    final mode =
                        TripModel.transportModeFromValue(data['transportMode']);
                    totalKm += distanceKm;
                    totalMins += TripModel.realisticDurationMinutes(
                      durationMinutes:
                          (data['durationMinutes'] as num?)?.round() ?? 0,
                      distanceKm: distanceKm,
                      transportMode: mode,
                    );
                  }

                  final noTripsYet =
                      completedTrips == 0 && endedEarlyTrips == 0;

                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Overview',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.darkNavy,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _statCard('Trips', '$completedTrips',
                                Icons.route_rounded, AppColors.primaryInk),
                            const SizedBox(width: 12),
                            _statCard(
                                'Distance',
                                '${totalKm.toStringAsFixed(1)} km',
                                Icons.map_rounded,
                                AppColors.pinGreen),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _statCard('Travel Time', _formatMinutes(totalMins),
                                Icons.timer_rounded, AppColors.primaryInk),
                            const SizedBox(width: 12),
                            _statCard('Ended Early', '$endedEarlyTrips',
                                Icons.flag_rounded, AppColors.pinOrange),
                          ],
                        ),
                        if (noTripsYet) ...[
                          const SizedBox(height: 16),
                          Text(
                            'No trips yet. Finish a trip and your stats will show up here.',
                            style: TextStyle(
                                fontSize: 13, color: AppColors.secondaryText),
                          ),
                        ],
                        const SizedBox(height: 24),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _strongBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.auto_graph_rounded,
                                      color: AppColors.primaryInk),
                                  const SizedBox(width: 8),
                                  Text(
                                    'How ETA works',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.darkNavy,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'ETA learns from your own completed trips for the selected transport type. '
                                'Trips you end early are not used. '
                                'Until there are enough matching trips, it uses a trained model for Egypt, '
                                'and then a transport-specific estimate.',
                                style: TextStyle(
                                  color: AppColors.secondaryText,
                                  fontSize: 13,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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