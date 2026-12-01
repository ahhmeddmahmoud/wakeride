import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';

class TripDetailsScreen extends StatelessWidget {
  const TripDetailsScreen({super.key, required this.data});

  /// The raw Firestore trip document passed from Trip History.
  final Map<String, dynamic> data;

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  Widget _statTile(IconData icon, String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(height: 6),
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.darkNavy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: AppColors.secondaryText),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style:
                  TextStyle(fontSize: 13, color: AppColors.secondaryText)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.darkNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle

    final startName = data['startLocationName'] as String? ?? 'Start';
    final destName = data['destinationName'] as String? ?? 'Destination';
    final date = (data['dateTime'] as Timestamp?)?.toDate();
    final endedAt = (data['endedAt'] as Timestamp?)?.toDate();
    final mode = TripModel.transportModeFromValue(data['transportMode']);
    final distanceKm = (data['distanceKm'] ?? 0.0).toDouble();
    final durationMinutes = TripModel.realisticDurationMinutes(
      durationMinutes: (data['durationMinutes'] ?? 0) as int,
      distanceKm: distanceKm,
      transportMode: mode,
    );
    final radiusMeters = (data['alertRadiusMeters'] ?? 0).toDouble();
    final alertSound = data['alertSound'] as bool? ?? true;
    final alertVibration = data['alertVibration'] as bool? ?? true;
    final alertType = alertSound && alertVibration
        ? 'Sound + Vibration'
        : alertSound
            ? 'Sound'
            : alertVibration
                ? 'Vibration'
                : 'Silent';
    final isCompleted =
        data['isCompleted'] as bool? ?? (data['status'] == 'completed');

    final startLat = (data['startLatitude'] as num?)?.toDouble();
    final startLng = (data['startLongitude'] as num?)?.toDouble();
    final destLat = (data['destLatitude'] as num?)?.toDouble();
    final destLng = (data['destLongitude'] as num?)?.toDouble();
    final hasCoords =
        startLat != null && startLng != null && destLat != null && destLng != null;
    final startPoint = hasCoords ? LatLng(startLat, startLng) : null;
    final destPoint = hasCoords ? LatLng(destLat, destLng) : null;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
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
                      'Trip Details',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.darkNavy,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isCompleted
                          ? AppColors.pinGreen.withValues(alpha: 0.12)
                          : AppColors.pinOrange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isCompleted ? 'Completed' : 'In progress',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isCompleted
                            ? AppColors.pinGreen
                            : AppColors.pinOrange,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // Map with start/end pins
                    if (hasCoords)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                          height: 200,
                          child: FlutterMap(
                            options: MapOptions(
                              initialCameraFit: CameraFit.bounds(
                                bounds: LatLngBounds(
                                    startPoint!, destPoint!),
                                padding: const EdgeInsets.all(48),
                              ),
                            ),
                            children: [
                              TileLayer(
                                urlTemplate:
                                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName:
                                    'com.wakeride.wakeride',
                                tileProvider: NetworkTileProvider(
                                  headers: {
                                    'User-Agent':
                                        'WakeRide/1.0 (com.wakeride.wakeride)',
                                  },
                                ),
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: startPoint,
                                    width: 32,
                                    height: 32,
                                    child: const Icon(
                                        Icons.trip_origin_rounded,
                                        color: AppColors.pinGreen,
                                        size: 26),
                                  ),
                                  Marker(
                                    point: destPoint,
                                    width: 36,
                                    height: 36,
                                    child: const Icon(
                                        Icons.location_on_rounded,
                                        color: AppColors.alertRed,
                                        size: 34),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (hasCoords) const SizedBox(height: 14),

                    // Route
                    _card(
                      child: Row(
                        children: [
                          Column(
                            children: [
                              const Icon(Icons.trip_origin_rounded,
                                  color: AppColors.pinGreen, size: 18),
                              Container(
                                width: 2,
                                height: 22,
                                color: AppColors.border,
                              ),
                              const Icon(Icons.location_on_rounded,
                                  color: AppColors.alertRed, size: 18),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  startName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.darkNavy,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  destName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.darkNavy,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Stats
                    _card(
                      child: Row(
                        children: [
                          _statTile(
                            Icons.calendar_today_rounded,
                            'Date',
                            date != null
                                ? DateFormat('MMM d, yyyy').format(date)
                                : 'N/A',
                          ),
                          _statTile(Icons.route_rounded, 'Distance',
                              '${distanceKm.toStringAsFixed(1)} km'),
                          _statTile(Icons.schedule_rounded, 'Duration',
                              '$durationMinutes min'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Details
                    _card(
                      child: Column(
                        children: [
                          _detailRow('Transport', mode.label),
                          Divider(height: 1, color: AppColors.border),
                          _detailRow(
                            'Departure',
                            date != null
                                ? DateFormat('E, MMM d - h:mm a')
                                    .format(date)
                                : 'N/A',
                          ),
                          if (endedAt != null) ...[
                            Divider(height: 1, color: AppColors.border),
                            _detailRow(
                              'Arrived',
                              DateFormat('E, MMM d - h:mm a')
                                  .format(endedAt),
                            ),
                          ],
                          Divider(height: 1, color: AppColors.border),
                          _detailRow(
                            'Alert distance',
                            radiusMeters >= 1000
                                ? '${(radiusMeters / 1000).toStringAsFixed(0)} km before'
                                : '${radiusMeters.toInt()} m before',
                          ),
                          Divider(height: 1, color: AppColors.border),
                          _detailRow('Alert type', alertType),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
