import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/app_services.dart';
import '../../data/services/geofence_service.dart';
import '../../data/services/routing_service.dart';

class TripInProgressScreen extends StatefulWidget {
  const TripInProgressScreen({super.key});

  @override
  State<TripInProgressScreen> createState() => _TripInProgressScreenState();
}

class _TripInProgressScreenState extends State<TripInProgressScreen> {
  // This screen is always dark by design (mockup: Active Trip), independent
  // of the app theme.
  static const Color _bg = Color(0xFF141A33);
  static const Color _card = Color(0xFF1F2747);
  static const Color _cardSoft = Color(0xFF283156);
  static const Color _border = Color(0xFF343D63);
  static const Color _textSecondary = Color(0xFFA9B0CC);

  final MapController _mapController = MapController();
  bool _mapReady = false;
  bool _ending = false; // blocks a second End Trip tap
  RoadRoute? _roadRoute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoadRoute());
  }

  Future<void> _loadRoadRoute() async {
    final trip = Provider.of<TripRepository>(context, listen: false).activeTrip;
    if (trip == null) return;
    final route = await RoutingService.getRoadRoute(
      start: trip.startLocation,
      destination: trip.destinationLocation,
      transportMode: trip.transportMode,
    );
    if (!mounted || route == null) return;
    setState(() => _roadRoute = route);
    _fitTripMap(trip);
  }

  void _fitTripMap(TripModel trip) {
    if (!_mapReady) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: _roadRoute?.points ??
              [trip.startLocation, trip.destinationLocation],
          padding: const EdgeInsets.all(72),
          maxZoom: 15,
        ),
      );
    });
  }

  Widget _mapControl(IconData icon, VoidCallback onPressed) => Material(
        color: _card,
        elevation: 3,
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: onPressed,
          icon: Icon(icon, size: 20, color: Colors.white),
          visualDensity: VisualDensity.compact,
        ),
      );

  /// The rider's stop with the alarm "rings" around it.
  Widget _stopMarker() {
    Widget ring(double size, double alpha) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
                color: AppColors.primary.withValues(alpha: alpha), width: 2),
          ),
        );
    return Stack(
      alignment: Alignment.center,
      children: [
        ring(94, 0.2),
        ring(66, 0.4),
        ring(42, 0.65),
        const CircleAvatar(
          radius: 11,
          backgroundColor: AppColors.primary,
          child: CircleAvatar(radius: 4, backgroundColor: Colors.white),
        ),
      ],
    );
  }

  Widget _statColumn(String label, String value) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: _cardSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: _textSecondary),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tripRepo = Provider.of<TripRepository>(context);
    final trip = tripRepo.activeTrip;

    final LatLng currentPos = tripRepo.currentPosition ??
        trip?.startLocation ??
        const LatLng(31.2001, 29.9187);
    final LatLng destPos =
        trip?.destinationLocation ?? const LatLng(31.2156, 29.9553);

    // Live stats
    final remainingMeters = tripRepo.remainingDistanceMeters;
    final speedMps = tripRepo.currentSpeedMps;
    final totalMeters = (trip?.distanceKm ?? 0) * 1000;

    final String remainingText;
    if (remainingMeters == null) {
      // No GPS fix yet: the planned distance is measured from the picked
      // start point, not from where the phone is, so don't show it as live.
      remainingText = '--';
    } else if (remainingMeters < 1000) {
      remainingText = '${remainingMeters.round()} m';
    } else {
      remainingText = '${(remainingMeters / 1000).toStringAsFixed(1)} km';
    }

    final int etaMinutes;
    if (remainingMeters != null && speedMps != null && speedMps > 1) {
      etaMinutes = (remainingMeters / speedMps / 60).ceil();
    } else if (remainingMeters != null && totalMeters > 0) {
      etaMinutes =
          ((trip?.durationMinutes ?? 0) * remainingMeters / totalMeters).ceil();
    } else {
      etaMinutes = trip?.durationMinutes ?? 0;
    }

    final speedKmh = ((speedMps ?? 0) * 3.6).round();
    final progress = (remainingMeters != null && totalMeters > 0)
        ? (1 - remainingMeters / totalMeters).clamp(0.0, 1.0)
        : 0.0;

    // "Microbus · ميكروباص" → "Microbus" (لغة واحدة، زي شاشة الـ Home)
    final transportLabel = trip?.transportMode.label.split('·').first.trim();

    // أيقونات الـ status bar فاتحة عشان تبان على الخلفية الداكنة
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _bg,
        body: Stack(
          children: [
            // Interactive Map Area (dark tiles)
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: destPos,
                initialZoom: 14.0,
                initialCameraFit: CameraFit.coordinates(
                  coordinates: trip == null
                      ? [currentPos, destPos]
                      : [trip.startLocation, destPos],
                  padding: const EdgeInsets.all(72),
                  maxZoom: 15,
                ),
                onMapReady: () {
                  _mapReady = true;
                  if (trip != null) _fitTripMap(trip);
                },
              ),
              children: [
                // Esri World Dark Gray Canvas: free dark basemap, no API key.
                TileLayer(
                  urlTemplate:
                      'https://services.arcgisonline.com/arcgis/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}',
                  maxZoom: 16,
                  userAgentPackageName: 'com.wakeride.wakeride',
                  tileProvider: NetworkTileProvider(
                    headers: {
                      'User-Agent': 'WakeRide/1.0 (com.wakeride.wakeride)',
                    },
                  ),
                ),
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _roadRoute?.points ?? [currentPos, destPos],
                      strokeWidth: 5.0,
                      color: AppColors.accent,
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: currentPos,
                      width: 40,
                      height: 40,
                      child: const CircleAvatar(
                        backgroundColor: Colors.white,
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: AppColors.primary,
                          child: Icon(Icons.navigation,
                              color: AppColors.onPrimary, size: 18),
                        ),
                      ),
                    ),
                    Marker(
                      point: destPos,
                      width: 96,
                      height: 96,
                      child: _stopMarker(),
                    ),
                  ],
                ),
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1,
                  child: SimpleAttributionWidget(
                  source: const Text(
                    'Esri, © OpenStreetMap contributors',
                    style: TextStyle(color: _textSecondary, fontSize: 11),
                  ),
                  onTap: () => launchUrl(
                    Uri.parse(
                        'https://www.esri.com/en-us/legal/terms/full-master-agreement'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
                ),
              ],
            ),

            Positioned(
              right: 16,
              // Below the header, which grows with the font size.
              top: 60 + MediaQuery.textScalerOf(context).scale(52),
              child: Column(
                children: [
                  _mapControl(Icons.add, () {
                    final camera = _mapController.camera;
                    _mapController.move(camera.center,
                        (camera.zoom + 1).clamp(3.0, 18.0).toDouble());
                  }),
                  const SizedBox(height: 8),
                  _mapControl(Icons.remove, () {
                    final camera = _mapController.camera;
                    _mapController.move(camera.center,
                        (camera.zoom - 1).clamp(3.0, 18.0).toDouble());
                  }),
                  const SizedBox(height: 8),
                  _mapControl(Icons.my_location, () {
                    _mapController.move(currentPos, 15);
                  }),
                ],
              ),
            ),

            // Header Overlay
            SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 10),
                    ],
                  ),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: GeofenceService.instance.weakSignal,
                    builder: (context, weakSignal, _) {
                      final lost = tripRepo.gpsLost;
                      final weak = weakSignal && !lost;
                      return Row(
                        children: [
                          Icon(
                            lost
                                ? Icons.gps_off_rounded
                                : weak
                                    ? Icons.gps_not_fixed_rounded
                                    : Icons.gps_fixed_rounded,
                            color: lost
                                ? AppColors.alertRed
                                : weak
                                    ? AppColors.pinOrange
                                    : AppColors.accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    lost
                                        ? 'GPS Signal Lost'
                                        : weak
                                            ? 'GPS Signal Weak'
                                            : 'Live GPS Tracking Active',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: Colors.white)),
                                Text(
                                    lost
                                        ? 'Using time estimate - alarm still on'
                                        : weak
                                            ? 'Waiting for a clearer fix - go near a window or outside'
                                            : 'The alarm rings ${trip?.alertRadiusMeters.toInt() ?? 300} m before your stop',
                                    style: const TextStyle(
                                        fontSize: 11, color: _textSecondary)),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),

            // Bottom Control Card
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _border),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 15),
                  ],
                ),
                // Scrolls instead of covering the header on short screens.
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.6,
                ),
                child: SingleChildScrollView(
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Destination',
                                  style: TextStyle(
                                      fontSize: 12, color: _textSecondary)),
                              Text(
                                trip?.destinationName ?? 'University',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white),
                              ),
                              if (trip != null)
                                Row(
                                  children: [
                                    Icon(trip.transportMode.icon,
                                        size: 14, color: _textSecondary),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${transportLabel ?? ''} · $speedKmh km/h',
                                      style: const TextStyle(
                                          fontSize: 12, color: _textSecondary),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor: _cardSoft,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.accent),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _statColumn('Remaining', remainingText),
                        const SizedBox(width: 12),
                        _statColumn('To your stop', '$etaMinutes min'),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        // Test shortcut: only in debug builds.
                        if (kDebugMode) ...[
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.accent,
                              side: const BorderSide(color: AppColors.accent),
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () {
                              Navigator.pushNamed(context, '/wakeup_alert');
                            },
                            child: const Text('Test Alert',
                                style: TextStyle(fontSize: 13)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ],
                        Expanded(
                          flex: 2,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFFF8F80),
                              side: const BorderSide(
                                  color: Color(0xFFFF8F80), width: 1.5),
                              minimumSize: const Size(0, 52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: () async {
                              if (_ending) return;
                              _ending = true;
                              // Work out what really happened before the
                              // trip data is cleared by endTrip().
                              final remaining = tripRepo.remainingDistanceMeters;
                              final radius = trip?.alertRadiusMeters ?? 0;
                              final arrived = tripRepo.alertTriggered ||
                                  (remaining != null && remaining <= radius);
                              await tripRepo.endTrip(arrived: arrived);
                              if (!context.mounted) return;
                              Navigator.pushReplacementNamed(
                                context,
                                '/trip_completed',
                                arguments: <String, dynamic>{'arrived': arrived},
                              );
                            },
                            child: const Text('End Trip'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}