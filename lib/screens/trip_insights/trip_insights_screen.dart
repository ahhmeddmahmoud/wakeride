import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/app_ui.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import '../widgets/cached_stream_builder.dart';

class TripInsightsScreen extends StatelessWidget {
  const TripInsightsScreen({super.key});

  static String _formatMinutes(int minutes) {
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '$hours h' : '$hours h $rest min';
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.fromLTRB(Navigator.canPop(context) ? 8 : 20, 8, 16, 0),
      child: AppBackHeader(
        title: 'Trip Insights',
        showBack: Navigator.canPop(context),
      ),
    );
  }

  Widget _statCard(String title, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.darkNavy,
                ),
              ),
            ),
            Text(
              title,
              style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.secondaryText,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final user = FirebaseAuth.instance.currentUser;
    // أبيض نقي في الوضع الفاتح (زي باقي الشاشات)، ومن الـ theme في الداكن
    final pageBackground = AppColors.background;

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
                    padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionLabel('Overview'),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _statCard('Trips', '$completedTrips'),
                            const SizedBox(width: 10),
                            _statCard('Distance',
                                '${totalKm.toStringAsFixed(1)} km'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _statCard(
                                'Travel Time', _formatMinutes(totalMins)),
                            const SizedBox(width: 10),
                            _statCard('Ended Early', '$endedEarlyTrips'),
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
                        const SizedBox(height: 18),
                        _sectionLabel('How ETA works'),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Text(
                            'ETA learns from your own completed trips for the selected transport type. '
                            'Trips you end early are not used. '
                            'Until there are enough matching trips, it uses a trained model for Egypt, '
                            'and then a transport-specific estimate.',
                            style: TextStyle(
                              color: AppColors.darkNavy,
                              fontSize: 14,
                              height: 1.6,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: ExcludeSemantics(
                            child: Image.asset(
                              Theme.of(context).brightness == Brightness.dark
                                  ? 'assets/images/stop_art_dark.png'
                                  : 'assets/images/stop_art_light.png',
                              height: 130,
                            ),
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
