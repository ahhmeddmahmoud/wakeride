import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/app_services.dart';

class TripCompletedScreen extends StatelessWidget {
  const TripCompletedScreen({super.key});

  // حدود أوضح في الوضع الفاتح (زي باقي الشاشات)
  static Color get _strongBorder =>
      AppColors.isDarkMode ? AppColors.border : const Color(0xFFCDD1E0);

  Widget _buildConfetti({required bool arrived}) {
    const colors = [
      AppColors.primary,
      AppColors.pinOrange,
      AppColors.pinGreen,
      AppColors.alertRed,
      AppColors.accent,
    ];
    final random = math.Random(7);
    return SizedBox(
      width: 220,
      height: 160,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (arrived)
            for (var i = 0; i < 18; i++)
              Positioned(
                left: 20 + random.nextDouble() * 180,
                top: random.nextDouble() * 150,
                child: Container(
                  width: 5 + random.nextDouble() * 4,
                  height: 5 + random.nextDouble() * 4,
                  decoration: BoxDecoration(
                    color: colors[i % colors.length].withValues(alpha: 0.7),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(
              color: arrived ? AppColors.primary : AppColors.pinOrange,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: (arrived ? AppColors.primary : AppColors.pinOrange)
                      .withValues(alpha: 0.3),
                  blurRadius: 30,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: Icon(arrived ? Icons.check_rounded : Icons.flag_rounded,
                size: 56, color: arrived ? AppColors.onPrimary : Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _statRow(IconData icon, String label, String value) {
    return Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: AppColors.primaryInk),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 14, color: AppColors.secondaryText),
              ),
            ),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.darkNavy,
                ),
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
    // "Microbus · ميكروباص" → "Microbus" (لغة واحدة، زي باقي الشاشات)
    final transportLabel =
        trip?.transportMode.label.split('·').first.trim() ?? '--';
    final dateText = trip != null
        ? DateFormat('E, MMM d, yyyy  hh:mm a').format(trip.dateTime)
        : '';

    // زرار الرجوع بياخدك للهوم، مش لشاشات اختيار الوجهة اللي كانت قبل الرحلة.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
      },
      child: Scaffold(
        // أبيض نقي في الوضع الفاتح (زي باقي الشاشات)، ومن الـ theme في الداكن
        backgroundColor:
            AppColors.isDarkMode ? AppColors.background : Colors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        const SizedBox(height: 24),
                        _buildConfetti(arrived: arrived),
                        const SizedBox(height: 20),
                        Text(
                          arrived ? 'You have arrived!' : 'Trip ended',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: AppColors.darkNavy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          arrived
                              ? 'You reached $destination'
                              : 'You ended the trip before reaching $destination',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 14, color: AppColors.secondaryText),
                        ),
                        const SizedBox(height: 32),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: _strongBorder),
                          ),
                          child: Column(
                            children: [
                              _statRow(Icons.schedule_rounded, 'Trip Duration',
                                  durationText),
                              Divider(height: 1, color: AppColors.border),
                              _statRow(Icons.route_rounded, 'Planned Distance',
                                  distanceText),
                              Divider(height: 1, color: AppColors.border),
                              _statRow(
                                  trip?.transportMode.icon ??
                                      Icons.directions_bus_rounded,
                                  'Transport Type',
                                  transportLabel),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (dateText.isNotEmpty)
                          Text(
                            dateText,
                            style: TextStyle(
                                fontSize: 12, color: AppColors.secondaryText),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => Navigator.pushNamedAndRemoveUntil(
                      context, '/home', (route) => false),
                  child: const Text('Back to Home'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
