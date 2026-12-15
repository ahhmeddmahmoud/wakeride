import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/trip_repository.dart';
import '../../data/services/geofence_service.dart';
import '../../data/services/routing_service.dart';

class TripInProgressScreen extends StatefulWidget {
  const TripInProgressScreen({super.key});

  @override
  State<TripInProgressScreen> createState() => _TripInProgressScreenState();
}

class _TripInProgressScreenState extends State<TripInProgressScreen> {
  final MapController _mapController = MapController();
  // Measures the bottom sheet, so the map keeps the route above it.
  final GlobalKey _sheetKey = GlobalKey();
  bool _mapReady = false;
  bool _ending = false; // blocks a second End Trip tap
  RoadRoute? _roadRoute;
  // Kept so the screen does not flash the empty state while a trip is being
  // ended (the repository clears the trip a moment before we navigate away).
  TripModel? _lastTrip;

  // The map follows the app theme: light map by day, dark map by night.
  bool get _dark => Theme.of(context).brightness == Brightness.dark;
  Color get _sheetColor =>
      _dark ? AppColors.darkSurface : AppColors.lightBackground;
  Color get _innerCardColor =>
      _dark ? AppColors.darkBackground : AppColors.lightSurface;

  /// The stop and the alarm "rings" are coral in both themes.
  static const Color _coral = AppColors.darkAlert;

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
      final screenHeight = MediaQuery.sizeOf(context).height;
      final sheet = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
      // Room for the status pill above and the sheet below. On very short
      // screens the sheet is large, so always leave some map to fit into.
      const top = 120.0;
      final bottom = math.max(
        72.0,
        math.min((sheet?.size.height ?? 0) + 40, screenHeight - top - 80),
      );
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: _roadRoute?.points ??
              [trip.startLocation, trip.destinationLocation],
          padding: EdgeInsets.fromLTRB(56, top, 80, bottom),
          maxZoom: 15,
        ),
      );
    });
  }

  Widget _mapControl(IconData icon, String label, VoidCallback onPressed) =>
      Material(
        color: _sheetColor,
        elevation: 3,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: label,
          onPressed: onPressed,
          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
          icon: Icon(icon, size: 22, color: AppColors.darkNavy),
        ),
      );

  /// The bus: a white disc with the vehicle icon and a sleeping "z z Z".
  Widget _busMarker(IconData icon) {
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.lightPrimary, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 6),
            ],
          ),
          child: Icon(icon, size: 22, color: AppColors.lightPrimary),
        ),
        Positioned(
          top: -22,
          right: -10,
          child: Text(
            'z z Z',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _dark ? Colors.white : AppColors.lightText,
            ),
          ),
        ),
      ],
    );
  }

  /// The rider's stop: a coral bell with the alarm "rings" around it.
  Widget _stopMarker() {
    Widget ring(double size, double alpha) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border:
                Border.all(color: _coral.withValues(alpha: alpha), width: 1.5),
          ),
        );
    return Stack(
      alignment: Alignment.center,
      children: [
        ring(96, 0.22),
        ring(72, 0.4),
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: _coral,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: const Icon(Icons.notifications_active_outlined,
              size: 24, color: AppColors.darkOnPrimary),
        ),
      ],
    );
  }

  /// "Alarm on · GPS good" pill; longer hint only when the signal is not good.
  Widget _statusPill(TripRepository tripRepo) {
    return ValueListenableBuilder<bool>(
      valueListenable: GeofenceService.instance.weakSignal,
      builder: (context, weakSignal, _) {
        final lost = tripRepo.gpsLost;
        final weak = weakSignal && !lost;
        final String title = lost
            ? 'GPS lost · alarm on'
            : weak
                ? 'Alarm on · GPS weak'
                : 'Alarm on · GPS good';
        final String? hint = lost
            ? 'Using time estimate - alarm still on'
            : weak
                ? 'Waiting for a clearer fix - go near a window or outside'
                : null;
        final dotColor = lost
            ? AppColors.alert
            : weak
                ? AppColors.pinOrange
                : AppColors.primary;
        return Semantics(
          liveRegion: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _sheetColor.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(color: Color(0x26000000), blurRadius: 8),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration:
                      BoxDecoration(color: dotColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.darkNavy,
                        ),
                      ),
                      if (hint != null)
                        Text(
                          hint,
                          style: TextStyle(
                              fontSize: 12, color: AppColors.secondaryText),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// An accidental tap must not turn the alarm off.
  Future<bool> _confirmEndTrip() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('End this trip?'),
        content: const Text('The alarm for this stop will be turned off.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep going'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('End', style: TextStyle(color: AppColors.alert)),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  /// Shown when this screen is opened with no trip running.
  Widget _noTripScaffold() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.directions_bus_outlined,
                    size: 56, color: AppColors.primaryInk),
                const SizedBox(height: 16),
                Text(
                  'No trip in progress',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.darkNavy,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Start a trip from Home and it will show up here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: AppColors.secondaryText,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pushNamedAndRemoveUntil(
                        context, '/home', (route) => false),
                    child: const Text('Back to Home'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tripRepo = Provider.of<TripRepository>(context);
    final trip = tripRepo.activeTrip ?? (_ending ? _lastTrip : null);
    if (trip == null) return _noTripScaffold();
    _lastTrip = trip;

    final LatLng currentPos = tripRepo.currentPosition ?? trip.startLocation;
    final LatLng destPos = trip.destinationLocation;

    final remainingMeters = tripRepo.remainingDistanceMeters;
    final speedMps = tripRepo.currentSpeedMps;
    final totalMeters = trip.distanceKm * 1000;

    final String distanceValue;
    final String distanceUnit;
    if (remainingMeters == null) {
      // No GPS fix yet: the planned distance is measured from the picked
      // start point, not from where the phone is, so don't show it as live.
      distanceValue = '--';
      distanceUnit = 'km';
    } else if (remainingMeters < 1000) {
      distanceValue = '${remainingMeters.round()}';
      distanceUnit = 'm';
    } else {
      distanceValue = (remainingMeters / 1000).toStringAsFixed(1);
      distanceUnit = 'km';
    }

    final int etaMinutes;
    if (remainingMeters != null && speedMps != null && speedMps > 1) {
      etaMinutes = (remainingMeters / speedMps / 60).ceil();
    } else if (remainingMeters != null && totalMeters > 0) {
      etaMinutes =
          (trip.durationMinutes * remainingMeters / totalMeters).ceil();
    } else {
      etaMinutes = trip.durationMinutes;
    }

    final speedKmh = ((speedMps ?? 0) * 3.6).round();

    final transportLabel = trip.transportMode.label;
    final radius = trip.alertRadiusMeters.toInt();
    final dark = _dark;
    final routePoints = _roadRoute?.points ?? [currentPos, destPos];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark
          ? SystemUiOverlayStyle.light
              .copyWith(statusBarColor: Colors.transparent)
          : SystemUiOverlayStyle.dark
              .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor:
            dark ? AppColors.darkBackground : const Color(0xFFE9EDF2),
        body: Stack(
          children: [
            // Interactive map, same style family as the app theme.
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: destPos,
                initialZoom: 14.0,
                initialCameraFit: CameraFit.coordinates(
                  coordinates: [trip.startLocation, destPos],
                  padding: const EdgeInsets.all(72),
                  maxZoom: 15,
                ),
                onMapReady: () {
                  _mapReady = true;
                  _fitTripMap(trip);
                },
              ),
              children: [
                // Esri Gray Canvas (light / dark): free, no API key.
                TileLayer(
                  urlTemplate: dark
                      ? 'https://services.arcgisonline.com/arcgis/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}'
                      : 'https://services.arcgisonline.com/arcgis/rest/services/Canvas/World_Light_Gray_Base/MapServer/tile/{z}/{y}/{x}',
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
                      points: routePoints,
                      strokeWidth: 6.0,
                      color: AppColors.primary,
                      borderStrokeWidth: 2,
                      borderColor: dark
                          ? AppColors.darkBackground
                          : AppColors.lightBackground,
                      strokeCap: StrokeCap.round,
                      strokeJoin: StrokeJoin.round,
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: trip.startLocation,
                      width: 22,
                      height: 22,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border:
                              Border.all(color: AppColors.primary, width: 4),
                        ),
                      ),
                    ),
                    Marker(
                      point: destPos,
                      width: 96,
                      height: 96,
                      child: _stopMarker(),
                    ),
                    Marker(
                      point: currentPos,
                      width: 64,
                      height: 64,
                      child: _busMarker(trip.transportMode.icon),
                    ),
                  ],
                ),
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1,
                  child: SimpleAttributionWidget(
                    source: Text(
                      'Esri, © OpenStreetMap contributors',
                      style: TextStyle(
                          color: AppColors.secondaryText, fontSize: 11),
                    ),
                    backgroundColor: _sheetColor.withValues(alpha: 0.8),
                    onTap: () => launchUrl(
                      Uri.parse(
                          'https://www.esri.com/en-us/legal/terms/full-master-agreement'),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
                ),
              ],
            ),

            // Status pill (left) and map controls (right), below the status bar.
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _statusPill(tripRepo),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _mapControl(Icons.add, 'Zoom in', () {
                            final camera = _mapController.camera;
                            _mapController.move(camera.center,
                                (camera.zoom + 1).clamp(3.0, 18.0).toDouble());
                          }),
                          const SizedBox(height: 8),
                          _mapControl(Icons.remove, 'Zoom out', () {
                            final camera = _mapController.camera;
                            _mapController.move(camera.center,
                                (camera.zoom - 1).clamp(3.0, 18.0).toDouble());
                          }),
                          const SizedBox(height: 8),
                          _mapControl(Icons.my_location, 'My location', () {
                            _mapController.move(currentPos, 15);
                          }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                key: _sheetKey,
                decoration: BoxDecoration(
                  color: _sheetColor,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: const [
                    BoxShadow(color: Color(0x33000000), blurRadius: 16),
                  ],
                ),
                // Scrolls instead of covering the map on short screens.
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.62,
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          "Sleep well, I'm watching the road.",
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Semantics(
                                label:
                                    'Remaining distance $distanceValue $distanceUnit',
                                child: ExcludeSemantics(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Text(
                                          distanceValue,
                                          style: TextStyle(
                                            fontSize: 60,
                                            height: 1.1,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.darkNavy,
                                            fontFeatures: kTabularFigures,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          distanceUnit,
                                          style: TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.darkNavy,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '$etaMinutes min',
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.darkNavy,
                                      fontFeatures: kTabularFigures,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$speedKmh km/h · $transportLabel',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppColors.secondaryText,
                                      fontFeatures: kTabularFigures,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          constraints: const BoxConstraints(minHeight: 64),
                          decoration: BoxDecoration(
                            color: _innerCardColor,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.notifications_active_outlined,
                                  size: 24, color: AppColors.alert),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      trip.destinationName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.darkNavy,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'We ring $radius m before it',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.secondaryText,
                                        fontFeatures: kTabularFigures,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Test shortcut: only in debug builds.
                        if (kDebugMode) ...[
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: BorderSide(color: AppColors.primary),
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () {
                              Navigator.pushNamed(context, '/wakeup_alert');
                            },
                            child: const Text('Test Alert',
                                style: TextStyle(fontSize: 14)),
                          ),
                          const SizedBox(height: 10),
                        ],
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.alert,
                            side: BorderSide(color: AppColors.alert, width: 2),
                            minimumSize: const Size(0, 56),
                            textStyle: const TextStyle(
                              fontFamily: 'IBMPlexSansArabic',
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () async {
                            if (_ending) return;
                            _ending = true;
                            final confirmed = await _confirmEndTrip();
                            // The trip may have ended from the wake-up
                            // screen while the question was open.
                            if (!confirmed || !tripRepo.hasActiveTrip) {
                              _ending = false;
                              return;
                            }
                            // Work out what really happened before the
                            // trip data is cleared by endTrip().
                            final remaining = tripRepo.remainingDistanceMeters;
                            final radius = trip.alertRadiusMeters;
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
                      ],
                    ),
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
