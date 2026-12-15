import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/app_services.dart';
import '../../core/theme/app_text.dart';
import '../widgets/app_ui.dart';
import '../widgets/wakeride_mark.dart';

class TripCompletedScreen extends StatelessWidget {
  const TripCompletedScreen({super.key});

  /// Stat tile: icon, bold value and a muted label under it.
  Widget _statTile(IconData icon, String label, String value) {
    return SoftCard(
      minHeight: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 24, color: AppColors.primaryInk),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.darkNavy,
                    fontFeatures: kTabularFigures,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style:
                      TextStyle(fontSize: 13, color: AppColors.secondaryText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The "arrived" hero: the awake rider at the stop (day or night).
  Widget _hero(BuildContext context, double width, double height) {
    final dark = AppColors.isDarkMode;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: Image.asset(
              dark
                  ? 'assets/images/hero_wake_dark.png'
                  : 'assets/images/hero_wake_light.png',
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
              cacheWidth:
                  (width * MediaQuery.devicePixelRatioOf(context)).round(),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.0,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      WakeRideMark(size: 32),
                      SizedBox(width: 10),
                      Text(
                        'WakeRide',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.lightText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "Trip ended" mark: a bus with a small bell badge on a soft disc.
  Widget _endedMark() {
    return ExcludeSemantics(
      child: SizedBox(
        width: 150,
        height: 150,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.directions_bus_rounded,
                  size: 72, color: AppColors.primaryInk),
            ),
            Positioned(
              top: 8,
              right: 14,
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: AppColors.darkAlert,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.notifications_active_outlined,
                    size: 20, color: AppColors.darkOnPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final tripRepo = Provider.of<TripRepository>(context, listen: false);
    final TripModel? trip = tripRepo.lastCompletedTrip;

    final destination = trip?.destinationName ?? 'your destination';
    // Sent by the trip screen: whether the person really got there. Without
    // it (other entry points) keep the old behaviour: arrived.
    final args = ModalRoute.of(context)?.settings.arguments;
    final arrived = args is Map ? args['arrived'] != false : true;
    // endTrip() already stores the measured trip time in lastCompletedTrip.
    final minutes = trip?.durationMinutes;
    final durationText = minutes == null
        ? '--'
        : minutes == 1
            ? '1 minute'
            : '$minutes minutes';
    final distanceText =
        trip != null ? '${trip.distanceKm.toStringAsFixed(1)} km' : '--';
    // "Microbus · ميكروباص" -> "Microbus" (one language only, like the other
    // screens).
    final transportLabel =
        trip?.transportMode.label.split('·').first.trim() ?? '--';
    final dateText = trip != null
        ? DateFormat('E, MMM d, yyyy  hh:mm a').format(trip.dateTime)
        : '';

    // The back button goes Home, not to the destination screens that came
    // before the trip.
    final stats = Column(
      children: [
        _statTile(Icons.schedule_rounded, 'Trip Duration', durationText),
        const SizedBox(height: 10),
        _statTile(Icons.route_rounded, 'Planned Distance', distanceText),
        const SizedBox(height: 10),
        _statTile(trip?.transportMode.icon ?? Icons.directions_bus_rounded,
            'Transport Type', transportLabel),
        if (dateText.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            dateText,
            style: TextStyle(fontSize: 13, color: AppColors.secondaryText),
          ),
        ],
      ],
    );

    final backButton = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: ElevatedButton(
          onPressed: () => Navigator.pushNamedAndRemoveUntil(
              context, '/home', (route) => false),
          child: const Text('Back to Home'),
        ),
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Arrived: light sky behind the status bar. Ended: plain background.
        value: (arrived || !AppColors.isDarkMode
                ? SystemUiOverlayStyle.dark
                : SystemUiOverlayStyle.light)
            .copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final height = constraints.maxHeight;
              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                            minHeight: height - 96 > 0 ? height - 96 : 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (arrived)
                              _hero(
                                  context,
                                  width,
                                  math.min(width * 1350 / 1170,
                                      math.max(200.0, height * 0.4)))
                            else
                              SafeArea(
                                bottom: false,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 48),
                                  child: Center(child: _endedMark()),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                              child: Column(
                                crossAxisAlignment: arrived
                                    ? CrossAxisAlignment.start
                                    : CrossAxisAlignment.center,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: Text(
                                      arrived
                                          ? 'You have arrived!'
                                          : 'Trip ended',
                                      textAlign: arrived
                                          ? TextAlign.start
                                          : TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 32,
                                        height: 1.15,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.darkNavy,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    destination,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: arrived
                                        ? TextAlign.start
                                        : TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.darkNavy,
                                    ),
                                  ),
                                  if (!arrived) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'You ended the trip before reaching your stop.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 14,
                                          color: AppColors.secondaryText),
                                    ),
                                  ],
                                  const SizedBox(height: 20),
                                  stats,
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  backButton,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
