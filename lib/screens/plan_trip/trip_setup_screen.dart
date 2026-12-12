import 'dart:async';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/app_services.dart';
import '../../data/services/geocoding_service.dart';
import '../../data/services/geofence_service.dart';
import '../../data/services/routing_service.dart';
import '../../data/services/user_prefs_service.dart';
import 'select_destination_screen.dart';

/// Strips a leading Open Location Code (Plus Code), e.g. "WPMP+6VJ",
/// from a reverse-geocoded place name and returns the readable remainder.
/// Returns an empty string when the text was only a Plus Code.
String _dropPlusCode(String text) {
  final trimmed = text.trim();
  final match =
      RegExp(r'^[A-Z0-9]{2,8}\+[A-Z0-9]{2,6}\s*[،,]?\s*').firstMatch(trimmed);
  final withoutCode =
      match == null ? trimmed : trimmed.substring(match.end).trim();
  // A house number of 0 is a placeholder for "no number", not part of the
  // name, so drop it ("0 عزبه السعادات" -> "عزبه السعادات").
  return withoutCode
      .split(RegExp(r'\s+'))
      .where((word) => word != '0' && word != '٠')
      .join(' ');
}

class TripSetupScreen extends StatefulWidget {
  const TripSetupScreen({
    super.key,
    required this.destinationName,
    this.destinationSubtitle,
    required this.destinationLocation,
    this.initialTransportMode,
    this.initialStartName,
    this.initialStartLocation,
    this.initialRadiusMeters,
  });

  final String destinationName;
  final String? destinationSubtitle;
  final LatLng destinationLocation;
  // From Home's transport chips; null keeps the default (bus).
  final TransportMode? initialTransportMode;
  // Origin pinned (a saved trip's start);
  // null = device GPS (as before).
  final String? initialStartName;
  final LatLng? initialStartLocation;
  // Saved trip's alert radius; null keeps the default from preferences.
  final double? initialRadiusMeters;

  @override
  State<TripSetupScreen> createState() => _TripSetupScreenState();
}

class _TripSetupScreenState extends State<TripSetupScreen> {
  final geocoding.Geocoding _geocoder = geocoding.Geocoding(
    locale: const Locale('ar', 'EG'),
  );

  TransportMode _selectedTransportMode = TransportMode.bus;
  double _selectedRadiusMeters = 500.0;
  // 0 = Sound, 1 = Vibration, 2 = Sound + Vibration (mockup screen 4)
  int _alertType = 2;
  bool get _alertSound => _alertType != 1;
  bool get _alertVibration => _alertType != 0;
  bool _isSaving = false;
  bool _isSavingRoute = false;

  LatLng? _startLocation;
  String _startName = 'Current Location';
  bool _hasCurrentLocation = false;
  // true when the start was picked by the user (or pinned to a station).
  bool _hasCustomStart = false;

  List<TripModel> _userTripHistory = [];

  // حدود أوضح في الوضع الفاتح (زي باقي الشاشات)
  Color get _strongBorder =>
      AppColors.isDarkMode ? AppColors.border : const Color(0xFFCDD1E0);

  @override
  void initState() {
    super.initState();
    // Prefill from the saved Default Alert Preferences.
    final prefs = Provider.of<UserPrefsService>(context, listen: false);
    _selectedRadiusMeters = prefs.defaultAlertRadiusMeters;
    _alertType = prefs.defaultAlertType;
    // Home's transport chip (Microbus/Bus) wins over the bus default.
    if (widget.initialTransportMode != null) {
      _selectedTransportMode = widget.initialTransportMode!;
    }
    // A saved trip's radius wins over the preference default.
    if (widget.initialRadiusMeters != null) {
      _selectedRadiusMeters = widget.initialRadiusMeters!;
    }
    if (widget.initialStartLocation != null) {
      // Origin pinned to a saved trip's start.
      _startLocation = widget.initialStartLocation;
      if (widget.initialStartName == null) {
        _startName = 'Saved start point';
      } else {
        // A saved trip can carry a stored Plus Code as its start name;
        // show the readable part, and re-lookup when none remains.
        final pinnedName = _dropPlusCode(widget.initialStartName!);
        _startName = pinnedName.isNotEmpty ? pinnedName : 'Saved start point';
        if (pinnedName.isEmpty) {
          unawaited(_lookupStartName());
        }
      }
      _hasCurrentLocation = true;
      _hasCustomStart = true;
    } else {
      _loadCurrentLocation();
    }
    _fetchTripHistory();
  }

  Future<void> _changeStart() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => const SelectDestinationScreen(pickerMode: true),
      ),
    );
    if (!mounted || result == null) return;
    final pickedName = _dropPlusCode(result['name'] as String? ?? '');
    setState(() {
      _startName = pickedName.isNotEmpty ? pickedName : 'Selected place';
      _startLocation = LatLng(
        (result['latitude'] as num).toDouble(),
        (result['longitude'] as num).toDouble(),
      );
      _hasCurrentLocation = true;
      _hasCustomStart = true;
    });
  }

  Future<void> _loadCurrentLocation() async {
    final position = await LocationService.getCurrentPosition();
    if (!mounted || position == null) return;
    setState(() {
      _startLocation = LatLng(position.latitude, position.longitude);
      _hasCurrentLocation = true;
    });
    unawaited(_lookupStartName());
  }

  Future<void> _lookupStartName() async {
    final location = _startLocation;
    if (location == null) return;

    // Geoapify reverse first (needs the API key), then the device geocoder.
    final properties =
        await GeocodingService.geoapifyReverseProperties(location);
    if (properties != null) {
      // In rural areas Geoapify can lead with a Plus Code; take the first
      // candidate that still has readable text after stripping it.
      final name = <String?>[
        properties['name'] as String?,
        properties['address_line1'] as String?,
        properties['formatted'] as String?,
      ].whereType<String>().map(_dropPlusCode).firstWhere(
            (part) => part.isNotEmpty,
            orElse: () => '',
          );
      if (name.isNotEmpty && mounted) {
        setState(() => _startName = name);
        return;
      }
      // Only a Plus Code came back: fall through to the device geocoder.
    }

    try {
      final placemarks = await _geocoder.placemarkFromCoordinates(
        location.latitude,
        location.longitude,
      );
      if (placemarks.isNotEmpty && mounted) {
        final mark = placemarks.first;
        final placeName = [
          mark.name,
          mark.subLocality,
          mark.locality,
        ]
            .whereType<String>()
            .map(_dropPlusCode)
            .where((part) => part.isNotEmpty)
            .toSet()
            .take(2)
            .join('، ');
        if (placeName.isNotEmpty) {
          setState(() => _startName = placeName);
        }
      }
    } catch (error) {
      debugPrint('Device reverse geocoding failed (${error.runtimeType}).');
    }

    // Last resort: never leave a bare Plus Code as the start name.
    if (mounted &&
        _startName.trim().isNotEmpty &&
        _dropPlusCode(_startName).isEmpty) {
      setState(() => _startName =
          _hasCustomStart ? 'Saved start point' : 'Current Location');
    }
  }

  Future<void> _fetchTripHistory() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .collection('trips')
          .get();

      final fetchedTrips = snapshot.docs
          .map((doc) => TripModel.fromFirestore(doc.id, doc.data()))
          .toList();

      if (mounted) setState(() => _userTripHistory = fetchedTrips);
    } catch (error) {
      debugPrint('Trip history fetch failed (${error.runtimeType}).');
    }
  }

  Future<void> _savePlannedRoute() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to save your trips.')),
      );
      return;
    }
    final start = _startLocation;
    if (start == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location is needed to save this route.')),
      );
      return;
    }
    setState(() => _isSavingRoute = true);
    try {
      final id =
          '${_selectedTransportMode.name}_${start.latitude.toStringAsFixed(5)}_${start.longitude.toStringAsFixed(5)}_${widget.destinationLocation.latitude.toStringAsFixed(5)}_${widget.destinationLocation.longitude.toStringAsFixed(5)}'
              .replaceAll('.', '_');
      unawaited(FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('savedTrips')
          .doc(id)
          .set({
        'title': '$_startName → ${widget.destinationName}',
        'startLocationName': _startName,
        'destinationName': widget.destinationName,
        'startLatitude': start.latitude,
        'startLongitude': start.longitude,
        'destLatitude': widget.destinationLocation.latitude,
        'destLongitude': widget.destinationLocation.longitude,
        'transportMode': _selectedTransportMode.name,
        'transportModeLabel': _selectedTransportMode.label,
        'alertRadiusMeters': _selectedRadiusMeters,
        'savedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true))
          .catchError((Object e) {
        debugPrint('Firestore write failed (${e.runtimeType}).');
      }));
      await UserPrefsService.logEvent(
        type: 'trip_saved',
        title: 'Trip saved',
        body: '$_startName → ${widget.destinationName}',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Trip saved to Saved Trips.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save this trip. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingRoute = false);
    }
  }

  Future<void> _handleStartTrip(TripRepository tripRepo) async {
    if (!_hasCurrentLocation || _startLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              const Text('Turn on Location and allow WakeRide to access it.'),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: () => unawaited(LocationService.openSettings()),
          ),
        ),
      );
      return;
    }
    setState(() => _isSaving = true);

    final hasLocationPermission = await LocationService.checkPermissions();
    if (!hasLocationPermission) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Location permission is required to track.'),
            action: SnackBarAction(
              label: 'Settings',
              onPressed: () => unawaited(LocationService.openSettings()),
            ),
          ),
        );
        setState(() => _isSaving = false);
      }
      return;
    }

    // The alarm follows the phone's real GPS, never the picked start point.
    // A custom start (or a saved trip's start) has no GPS fix behind it, so
    // get one now and stop if the phone cannot provide it.
    LatLng? gpsLocation = _hasCustomStart ? null : _startLocation;
    if (_hasCustomStart) {
      final position = await LocationService.getCurrentPosition();
      if (position != null) {
        gpsLocation = LatLng(position.latitude, position.longitude);
      }
    }
    if (gpsLocation == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
                'Could not get your location. Turn on Location, go near a window, then try again.'),
            action: SnackBarAction(
              label: 'Settings',
              onPressed: () => unawaited(LocationService.openSettings()),
            ),
          ),
        );
        setState(() => _isSaving = false);
      }
      return;
    }

    // Warn when the phone is already inside the alert distance: the alarm
    // would ring almost at once.
    final metersToDestination = GeofenceService.distanceMeters(
      gpsLocation.latitude,
      gpsLocation.longitude,
      widget.destinationLocation.latitude,
      widget.destinationLocation.longitude,
    );
    if (metersToDestination <= _selectedRadiusMeters) {
      if (!mounted) return;
      final startAnyway = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Destination is very close'),
          content: Text(
            'You are about ${metersToDestination.round()} m from the destination, '
            'inside the ${_radiusLabel(_selectedRadiusMeters)} alert distance. '
            'The alarm will ring almost right away.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Start anyway'),
            ),
          ],
        ),
      );
      if (startAnyway != true) {
        if (mounted) setState(() => _isSaving = false);
        return;
      }
    }

    var notificationsAllowed = true;
    try {
      notificationsAllowed =
          await NotificationService.requestNotificationPermission() ?? true;
      if (notificationsAllowed) {
        await NotificationService.requestFullScreenIntentOnce();
      }
    } catch (_) {
      // Foreground sound and vibration still work if notifications are denied.
    }
    if (!mounted) return;
    if (!notificationsAllowed) {
      final startAnyway = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Notifications are off'),
          content: const Text(
            'The alarm cannot show over the lock screen or other apps. '
            'Allow notifications for WakeRide in your phone settings.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Start anyway'),
            ),
          ],
        ),
      );
      if (startAnyway != true) {
        if (mounted) setState(() => _isSaving = false);
        return;
      }
    }

    const Distance distanceCalculator = Distance();
    final distanceKm = double.parse(
      (distanceCalculator.as(LengthUnit.Meter, _startLocation!,
                  widget.destinationLocation) /
              1000.0)
          .toStringAsFixed(1),
    );

    // Road distance for the ML model (it learned from road distances). If the
    // routing service is slow or offline, the straight-line distance is used.
    double? roadDistanceKm;
    try {
      final route = await RoutingService.getRoadRoute(
        start: _startLocation!,
        destination: widget.destinationLocation,
        transportMode: _selectedTransportMode,
      ).timeout(const Duration(seconds: 4), onTimeout: () => null);
      roadDistanceKm = route?.distanceKm;
    } catch (_) {
      roadDistanceKm = null;
    }

    final localOnlyTrips = tripRepo.trips
        .where((trip) => !_userTripHistory.any((saved) => saved.id == trip.id));
    final combinedHistory = [..._userTripHistory, ...localOnlyTrips];
    final etaEstimate = await EtaPredictionService.estimateWithMl(
      distanceKm: distanceKm > 0 ? distanceKm : 1.0,
      history: combinedHistory,
      transportMode: _selectedTransportMode,
      startLocation: _startLocation,
      destinationLocation: widget.destinationLocation,
      roadDistanceKm: roadDistanceKm,
    );

    final currentUser = FirebaseAuth.instance.currentUser;
    final tripId = DateTime.now().millisecondsSinceEpoch.toString();

    final newTrip = TripModel(
      id: tripId,
      title: '$_startName → ${widget.destinationName}',
      startLocationName: _startName,
      destinationName: widget.destinationName,
      startLocation: _startLocation!,
      destinationLocation: widget.destinationLocation,
      alertRadiusMeters: _selectedRadiusMeters,
      dateTime: DateTime.now(),
      durationMinutes: etaEstimate.minutes,
      distanceKm: distanceKm,
      roadDistanceKm: roadDistanceKm,
      isCompleted: false,
      transportMode: _selectedTransportMode,
      alertSound: _alertSound,
      alertVibration: _alertVibration,
    );

    try {
      if (currentUser != null) {
        unawaited(FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser.uid)
            .collection('trips')
            .doc(tripId)
            .set({
          'id': tripId,
          'title': newTrip.title,
          'startLocationName': _startName,
          'destinationName': widget.destinationName,
          'transportMode': _selectedTransportMode.name,
          'startLatitude': _startLocation!.latitude,
          'startLongitude': _startLocation!.longitude,
          'destLatitude': widget.destinationLocation.latitude,
          'destLongitude': widget.destinationLocation.longitude,
          'alertRadiusMeters': _selectedRadiusMeters,
          'dateTime': FieldValue.serverTimestamp(),
          'durationMinutes': etaEstimate.minutes,
          'distanceKm': distanceKm,
          if (roadDistanceKm != null) 'roadDistanceKm': roadDistanceKm,
          'isCompleted': false,
          'status': 'in_progress',
          'alertSound': _alertSound,
          'alertVibration': _alertVibration,
        })
            .catchError((Object e) {
          debugPrint('Firestore write failed (${e.runtimeType}).');
        }));
        await UserPrefsService.logEvent(
          type: 'trip_started',
          title: 'Trip started',
          body: '$_startName → ${widget.destinationName}',
        );
      }

      final trackingStarted = await tripRepo.startTrip(newTrip);
      if (!trackingStarted) {
        throw StateError(
            'Location permission is required to start trip tracking.');
      }

      // نبدأ مراقبة الاقتراب من المحطة
      unawaited(GeofenceService.instance.start(
        lat: widget.destinationLocation.latitude,
        lng: widget.destinationLocation.longitude,
        name: widget.destinationName,
        radiusMeters: _selectedRadiusMeters,
        startLat: gpsLocation.latitude,
        startLng: gpsLocation.longitude,
      ));

      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/trip_in_progress',
        (route) => route.settings.name == '/home',
      );
    } catch (_) {
      // لو الرحلة اتسجلت في Firestore بس التتبع ما بدأش، نمسحها عشان ما تفضلش
      // "in_progress" للأبد (وتبان في الإحصائيات بالغلط).
      if (currentUser != null) {
        try {
          unawaited(FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .collection('trips')
              .doc(tripId)
              .delete()
              .catchError((Object e) {
            debugPrint('Firestore delete failed (${e.runtimeType}).');
          }));
        } catch (_) {}
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Could not start the trip. Check your connection and try again.'),
          backgroundColor: AppColors.alertRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildTransportChip(TransportMode mode) {
    final isSelected = _selectedTransportMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _selectedTransportMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.primary : _strongBorder,
          ),
        ),
        child: Column(
          children: [
            Icon(mode.icon,
                size: 24,
                color: isSelected ? AppColors.onPrimary : AppColors.darkNavy),
            const SizedBox(height: 6),
            Text(
              mode.label.split(' · ').first,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isSelected ? AppColors.onPrimary : AppColors.darkNavy,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _radiusLabel(double meters) {
    if (meters >= 1000) {
      final km = meters / 1000;
      return km == km.roundToDouble() ? '${km.toInt()} km' : '$km km';
    }
    return '${meters.round()} m';
  }

  Widget _buildRadiusOption(double radius, String label) {
    final isSelected = _selectedRadiusMeters == radius;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedRadiusMeters = radius),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.cardBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isSelected ? AppColors.primary : _strongBorder,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? AppColors.onPrimary : AppColors.darkNavy),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAlertTypeOption(String label, int value) {
    final isSelected = _alertType == value;
    return InkWell(
      onTap: () => setState(() => _alertType = value),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? AppColors.primaryInk : _strongBorder,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? Center(
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.primaryInk,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.darkNavy,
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
    final startLocation = _startLocation;

    double distanceKm = 0;
    int etaMinutes = 0;
    if (startLocation != null) {
      const Distance distanceCalculator = Distance();
      distanceKm = double.parse(
        (distanceCalculator.as(LengthUnit.Meter, startLocation,
                    widget.destinationLocation) /
                1000.0)
            .toStringAsFixed(1),
      );
      final localOnlyTrips = tripRepo.trips.where(
          (trip) => !_userTripHistory.any((saved) => saved.id == trip.id));
      final combinedHistory = [..._userTripHistory, ...localOnlyTrips];
      etaMinutes = EtaPredictionService.estimate(
        distanceKm: distanceKm > 0 ? distanceKm : 1.0,
        history: combinedHistory,
        transportMode: _selectedTransportMode,
        startLocation: startLocation,
        destinationLocation: widget.destinationLocation,
      ).minutes;
    }

    final canStart = !_isSaving;

    return Scaffold(
      // أبيض نقي في الوضع الفاتح (زي باقي الشاشات)، ومن الـ theme في الداكن
      backgroundColor:
          AppColors.isDarkMode ? AppColors.background : Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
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
                        Expanded(
                          child: Text(
                            'Trip Setup',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: AppColors.darkNavy,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: _isSavingRoute ? null : _savePlannedRoute,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.cardBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _strongBorder),
                            ),
                            child: _isSavingRoute
                                ? const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : Icon(Icons.bookmark_border_rounded,
                                    size: 20, color: AppColors.primaryInk),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Start card
                    Text('Start',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.darkNavy)),
                    const SizedBox(height: 10),
                    Container(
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
                            backgroundColor: AppColors.secondary,
                            child: Icon(Icons.my_location_rounded,
                                color: AppColors.primaryInk, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _startName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: AppColors.darkNavy),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _hasCustomStart
                                      ? 'Custom start point'
                                      : 'Current location',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.secondaryText),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: _changeStart,
                            child: const Text('Change'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Destination card
                    Text('Destination',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.darkNavy)),
                    const SizedBox(height: 10),
                    Container(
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
                            backgroundColor: AppColors.secondary,
                            child: Icon(Icons.location_on_rounded,
                                color: AppColors.primaryInk, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.destinationName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: AppColors.darkNavy),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.destinationSubtitle ?? 'Egypt',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.secondaryText),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Change'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Transport type
                    Text('Transport Type',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.darkNavy)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: _buildTransportChip(TransportMode.bus)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _buildTransportChip(TransportMode.microbus)),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Alert distance
                    Text('Alert Distance',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.darkNavy)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _buildRadiusOption(1000, '1 km'),
                        const SizedBox(width: 10),
                        _buildRadiusOption(500, '500 m'),
                        const SizedBox(width: 10),
                        _buildRadiusOption(200, '200 m'),
                        // A saved trip can hold a radius outside the three
                        // presets; show it as a fourth selected chip so the
                        // value on screen matches what will be used.
                        if (_selectedRadiusMeters != 1000 &&
                            _selectedRadiusMeters != 500 &&
                            _selectedRadiusMeters != 200) ...[
                          const SizedBox(width: 10),
                          _buildRadiusOption(_selectedRadiusMeters,
                              _radiusLabel(_selectedRadiusMeters)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'When you travel fast, the alert starts a little earlier so you don’t miss your stop.',
                      style: TextStyle(
                          fontSize: 12, color: AppColors.secondaryText),
                    ),
                    const SizedBox(height: 24),

                    // Alert type
                    Text('Alert Type',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.darkNavy)),
                    const SizedBox(height: 6),
                    _buildAlertTypeOption('Sound', 0),
                    _buildAlertTypeOption('Vibration', 1),
                    _buildAlertTypeOption('Sound + Vibration', 2),
                    const SizedBox(height: 16),

                    // Trip estimate
                    if (startLocation != null)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.secondary,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.route_rounded,
                                color: AppColors.primaryInk, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '$distanceKm km from $_startName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.darkNavy),
                              ),
                            ),
                            Text(
                              '~$etaMinutes min',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Start button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: ElevatedButton(
                onPressed: canStart ? () => _handleStartTrip(tripRepo) : null,
                child: _isSaving
                    ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.primaryInk),
                      )
                    : const Text('Start Trip'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}