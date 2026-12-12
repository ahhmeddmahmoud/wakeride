import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/app_services.dart';

class TripDetailsScreen extends StatelessWidget {
  const TripDetailsScreen({super.key, required this.data, this.docId});

  /// The raw Firestore trip document passed from Trip History.
  final Map<String, dynamic> data;

  /// Firestore document id of this trip (needed to delete it).
  final String? docId;

  Future<void> _confirmDelete(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final tripRepo = Provider.of<TripRepository>(context, listen: false);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this trip?'),
        content: const Text(
          'It will be removed from your history and will no longer be used '
          'to estimate trip times.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: AppColors.alertRed),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final user = FirebaseAuth.instance.currentUser;
    final id = docId ?? data['id'] as String?;
    if (user == null || id == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete this trip.')),
      );
      return;
    }
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('trips')
          .doc(id)
          .delete();
      tripRepo.removeTrip(id);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Trip deleted')));
    } catch (error) {
      debugPrint('Trip delete failed (${error.runtimeType}).');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete the trip. Try again.')),
      );
    }
  }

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
          Icon(icon, size: 20, color: AppColors.primaryInk),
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
    final statusLabel =
        endedEarly ? 'Ended early' : (isCompleted ? 'Completed' : 'In progress');
    final statusColor = (isCompleted && !endedEarly)
        ? AppColors.pinGreen
        : AppColors.pinOrange;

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
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => _confirmDelete(context),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Icon(Icons.delete_outline_rounded,
                          size: 20, color: AppColors.alertRed),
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
                              endedEarly ? 'Ended' : 'Arrived',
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