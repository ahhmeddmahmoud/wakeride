import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/app_services.dart';
import '../../data/services/routing_service.dart';

class PlanTripScreen extends StatefulWidget {
  const PlanTripScreen({super.key, this.savedRoute});

  final Map<String, dynamic>? savedRoute;

  @override
  State<PlanTripScreen> createState() => _PlanTripScreenState();
}

class _PlanTripScreenState extends State<PlanTripScreen>
    with SingleTickerProviderStateMixin {
  static const String _geoapifyApiKey =
      String.fromEnvironment('GEOAPIFY_API_KEY');
  late final AnimationController _introController;
  final geocoding.Geocoding _geocoder = geocoding.Geocoding(
    locale: const Locale('ar', 'EG'),
  );
  final MapController _mapController = MapController();
  final TextEditingController _startSearchController =
      TextEditingController(text: 'Current Location');
  final TextEditingController _destSearchController =
      TextEditingController(text: 'Arab Open University');

  static const LatLng _aouCampus = LatLng(30.155236, 31.612892);
  LatLng _startLocation = _aouCampus;
  LatLng _destLocation = _aouCampus;
  RoadRoute? _roadRoute;
  bool _isLoadingRoute = false;
  bool _mapReady = false;
  int _routeRequestId = 0;

  double _selectedRadiusMeters = 300.0;
  bool _isSaving = false;

  // متغيرات قائمة الاقتراحات الحية
  List<dynamic> _destSuggestions = [];
  bool _showDestSuggestions = false;
  bool _isFetchingSuggestions = false;
  String? _suggestionMessage;
  Timer? _suggestionDebounce;
  Timer? _destinationNameDebounce;
  int _suggestionRequestId = 0;
  int _destinationNameRequestId = 0;
  bool _hasCurrentLocation = false;
  TransportMode _selectedTransportMode = TransportMode.bus;

  List<TripModel> _userTripHistory = [];
  bool _isLoadingHistory = true;

  @override
  void initState() {
    super.initState();
    final savedRoute = widget.savedRoute;
    if (savedRoute != null) {
      _destSearchController.text = savedRoute['destinationName'] as String? ??
          _destSearchController.text;
      final lat = savedRoute['destLatitude'];
      final lng = savedRoute['destLongitude'];
      if (lat is num && lng is num) {
        _destLocation = LatLng(lat.toDouble(), lng.toDouble());
      }
      _selectedTransportMode =
          TripModel.transportModeFromValue(savedRoute['transportMode']);
      final radius = savedRoute['alertRadiusMeters'];
      if (radius is num) _selectedRadiusMeters = radius.toDouble();
    }
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
    _fetchTripHistoryFromFirestore();
    _loadCurrentLocation();
  }

  Widget _enter(int index, Widget child) {
    final start = index * 0.085;
    final animation = CurvedAnimation(
      parent: _introController,
      curve: Interval(start, (start + 0.42).clamp(0.0, 1.0).toDouble(),
          curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final value = animation.value;
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - value)),
            child: child,
          ),
        );
      },
    );
  }

  Future<void> _loadCurrentLocation() async {
    final position = await LocationService.getCurrentPosition();
    if (!mounted) return;
    if (position != null) {
      final currentLocation = LatLng(position.latitude, position.longitude);
      setState(() {
        _startLocation = currentLocation;
        _hasCurrentLocation = true;
      });
      unawaited(_lookupCurrentLocationName(currentLocation));
      await _loadRoadRoute();
    }
  }

  Future<void> _lookupCurrentLocationName(LatLng location) async {
    final geoapifyName = await _reverseGeoapify(location);
    if (geoapifyName != null && mounted) {
      setState(() => _startSearchController.text = geoapifyName);
      return;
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
          mark.administrativeArea,
        ]
            .whereType<String>()
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .toSet()
            .take(3)
            .join('، ');
        if (placeName.isNotEmpty) {
          setState(() => _startSearchController.text = placeName);
          return;
        }
      }
    } catch (error) {
      debugPrint('Android reverse geocoding failed (${error.runtimeType}).');
    }

    final uri = Uri.https('photon.komoot.io', '/reverse', {
      'lat': location.latitude.toString(),
      'lon': location.longitude.toString(),
      'lang': 'ar',
    });
    try {
      final response = await http.get(uri, headers: {
        'User-Agent': 'WakeRide/1.0 (com.wakeride.wakeride)',
      }).timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List<dynamic>?;
      if (features == null || features.isEmpty || !mounted) return;
      final properties = (features.first as Map<String, dynamic>)['properties']
          as Map<String, dynamic>;
      final placeName = _formatPlaceName(properties);
      if (placeName.isNotEmpty) {
        setState(() => _startSearchController.text = placeName);
      }
    } catch (error) {
      debugPrint('Location lookup failed (${error.runtimeType}).');
    }
  }

  String _formatPlaceName(Map<String, dynamic> properties) {
    final formatted = properties['formatted'] as String?;
    if (formatted != null && formatted.trim().isNotEmpty) {
      return formatted.trim();
    }
    final firstLine = properties['address_line1'] as String?;
    final secondLine = properties['address_line2'] as String?;
    if (firstLine != null && firstLine.trim().isNotEmpty) {
      return [firstLine, secondLine]
          .whereType<String>()
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .toSet()
          .take(2)
          .join('، ');
    }
    final parts = [
      properties['name'],
      properties['street'],
      properties['district'],
      properties['city'],
      properties['state'],
    ]
        .whereType<String>()
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.toSet().take(3).join('، ');
  }

  Future<String?> _reverseGeoapify(LatLng location) async {
    if (_geoapifyApiKey.isEmpty) return null;
    final uri = Uri.https('api.geoapify.com', '/v1/geocode/reverse', {
      'lat': location.latitude.toString(),
      'lon': location.longitude.toString(),
      'lang': 'ar',
      'format': 'geojson',
      'apiKey': _geoapifyApiKey,
    });
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List<dynamic>?;
      if (features == null || features.isEmpty) return null;
      final properties = (features.first as Map<String, dynamic>)['properties']
              as Map<String, dynamic>? ??
          {};
      final name = _formatPlaceName(properties);
      return name.isEmpty ? null : name;
    } catch (error) {
      debugPrint('Geoapify reverse geocoding failed (${error.runtimeType}).');
      return null;
    }
  }

  Future<void> _lookupDestinationName(LatLng location, int requestId) async {
    final geoapifyName = await _reverseGeoapify(location);
    if (geoapifyName != null &&
        mounted &&
        requestId == _destinationNameRequestId) {
      setState(() => _destSearchController.text = geoapifyName);
      return;
    }

    try {
      final placemarks = await _geocoder.placemarkFromCoordinates(
        location.latitude,
        location.longitude,
      );
      if (placemarks.isNotEmpty &&
          mounted &&
          requestId == _destinationNameRequestId) {
        final mark = placemarks.first;
        final placeName = [
          mark.name,
          mark.subLocality,
          mark.locality,
          mark.administrativeArea,
        ]
            .whereType<String>()
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .toSet()
            .take(3)
            .join('، ');
        if (placeName.isNotEmpty) {
          setState(() => _destSearchController.text = placeName);
          return;
        }
      }
    } catch (error) {
      debugPrint('Android destination lookup failed (${error.runtimeType}).');
    }

    final uri = Uri.https('photon.komoot.io', '/reverse', {
      'lat': location.latitude.toString(),
      'lon': location.longitude.toString(),
      'lang': 'ar',
    });
    try {
      final response = await http.get(uri, headers: {
        'User-Agent': 'WakeRide/1.0 (com.wakeride.wakeride)',
      }).timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List<dynamic>?;
      if (features == null || features.isEmpty) return;
      final properties = (features.first as Map<String, dynamic>)['properties']
          as Map<String, dynamic>;
      final placeName = _formatPlaceName(properties);
      if (!mounted || requestId != _destinationNameRequestId) return;
      if (placeName.isNotEmpty) {
        setState(() => _destSearchController.text = placeName);
      }
    } catch (error) {
      debugPrint('Destination lookup failed (${error.runtimeType}).');
    }
  }

  void _queueDestinationNameLookup(LatLng location) {
    _destinationNameDebounce?.cancel();
    final requestId = ++_destinationNameRequestId;
    _destinationNameDebounce = Timer(
      const Duration(milliseconds: 500),
      () => _lookupDestinationName(location, requestId),
    );
  }

  void _fitMapToTrip() {
    if (!_mapReady) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: _roadRoute?.points ?? [_startLocation, _destLocation],
          padding: const EdgeInsets.all(44),
          maxZoom: 15,
        ),
      );
    });
  }

  void _zoomMap(double delta) {
    if (!_mapReady) return;
    final camera = _mapController.camera;
    _mapController.move(
      camera.center,
      (camera.zoom + delta).clamp(3.0, 18.0).toDouble(),
    );
  }

  Future<void> _loadRoadRoute() async {
    final requestId = ++_routeRequestId;
    final supportsRoadRoute = _selectedTransportMode == TransportMode.bus ||
        _selectedTransportMode == TransportMode.microbus ||
        _selectedTransportMode == TransportMode.other;
    if (!supportsRoadRoute || !_hasCurrentLocation) {
      setState(() {
        _roadRoute = null;
        _isLoadingRoute = false;
      });
      _fitMapToTrip();
      return;
    }

    setState(() => _isLoadingRoute = true);
    final route = await RoutingService.getRoadRoute(
      start: _startLocation,
      destination: _destLocation,
      transportMode: _selectedTransportMode,
    );
    if (!mounted || requestId != _routeRequestId) return;
    setState(() {
      _roadRoute = route;
      _isLoadingRoute = false;
    });
    _fitMapToTrip();
  }

  Future<void> _openDirectionsInGoogleMaps() async {
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'origin': '${_startLocation.latitude},${_startLocation.longitude}',
      'destination': '${_destLocation.latitude},${_destLocation.longitude}',
      if (_selectedTransportMode != TransportMode.other)
        'travelmode': 'transit',
    });
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }

  @override
  void dispose() {
    _introController.dispose();
    _suggestionDebounce?.cancel();
    _destinationNameDebounce?.cancel();
    _startSearchController.dispose();
    _destSearchController.dispose();
    super.dispose();
  }

  void _fetchSuggestions(String input) {
    _suggestionDebounce?.cancel();
    final query = input.trim();
    if (query.length < 2) {
      _suggestionRequestId++;
      setState(() {
        _destSuggestions = [];
        _showDestSuggestions = false;
        _isFetchingSuggestions = false;
        _suggestionMessage = null;
      });
      return;
    }

    final requestId = ++_suggestionRequestId;
    setState(() {
      _isFetchingSuggestions = true;
      _showDestSuggestions = false;
      _suggestionMessage = null;
    });
    _suggestionDebounce = Timer(const Duration(milliseconds: 400), () {
      _requestPlaceSuggestions(query, requestId);
    });
  }

  Future<void> _requestPlaceSuggestions(String query, int requestId) async {
    String? geoapifyFailureMessage;
    String? fallbackFailureMessage;
    if (_geoapifyApiKey.isNotEmpty) {
      try {
        final uri = Uri.https('api.geoapify.com', '/v1/geocode/autocomplete', {
          'text': query,
          'lang': 'ar',
          'limit': '6',
          'filter': 'countrycode:eg',
          'format': 'geojson',
          'apiKey': _geoapifyApiKey,
        });
        final response =
            await http.get(uri).timeout(const Duration(seconds: 8));
        if (!mounted || requestId != _suggestionRequestId) return;
        if (response.statusCode != 200) {
          geoapifyFailureMessage = switch (response.statusCode) {
            401 ||
            403 =>
              'The Geoapify key was rejected. Check the key settings.',
            429 => 'Place search reached its request limit. Try again shortly.',
            >= 500 => 'Place search is temporarily unavailable.',
            _ => 'Place search failed. Try another search.',
          };
          throw const FormatException('Place search request failed.');
        }
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final predictions = (data['features'] as List<dynamic>? ?? [])
            .map((feature) => <String, dynamic>{
                  ...(feature as Map<String, dynamic>),
                  '_source': 'geoapify',
                })
            .toList(growable: false);
        setState(() {
          _destSuggestions = predictions;
          _showDestSuggestions = true;
          _isFetchingSuggestions = false;
          _suggestionMessage = predictions.isEmpty
              ? 'No places found in Egypt. Try another name.'
              : null;
        });
        return;
      } catch (error) {
        if (!mounted || requestId != _suggestionRequestId) return;
        geoapifyFailureMessage ??=
            'Geoapify search is unavailable. Check your connection or API key.';
        debugPrint('Geoapify search failed (${error.runtimeType}).');
      }
    }

    final uri = Uri.https('photon.komoot.io', '/api', {
      'q': query,
      'lang': 'ar',
      'limit': '6',
      'countrycode': 'EG',
    });
    try {
      final response = await http.get(uri, headers: {
        'User-Agent': 'WakeRide/1.0 (com.wakeride.wakeride)',
      }).timeout(const Duration(seconds: 8));
      if (!mounted || requestId != _suggestionRequestId) return;
      if (response.statusCode != 200) {
        fallbackFailureMessage = response.statusCode == 429
            ? 'Place search reached its request limit. Try again shortly.'
            : 'Place search is temporarily unavailable.';
        throw const FormatException('Fallback place search failed.');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List<dynamic>? ?? [];
      setState(() {
        _destSuggestions = features;
        _showDestSuggestions = true;
        _isFetchingSuggestions = false;
        _suggestionMessage = features.isEmpty
            ? 'No places found in Egypt. Try another name.'
            : null;
      });
    } catch (error) {
      if (!mounted || requestId != _suggestionRequestId) return;
      fallbackFailureMessage ??=
          'Could not read place search results. Try again or choose the map point.';
      debugPrint('Place search failed (${error.runtimeType}).');
      var deviceResults = <Map<String, dynamic>>[];
      try {
        final locations = await _geocoder.locationFromAddress('$query, Egypt');
        for (final location in locations.take(6)) {
          if (location.latitude < 22 ||
              location.latitude > 32.2 ||
              location.longitude < 24.5 ||
              location.longitude > 36.9) {
            continue;
          }
          var placeName = query;
          final placemarks = await _geocoder.placemarkFromCoordinates(
            location.latitude,
            location.longitude,
          );
          if (placemarks.isNotEmpty) {
            final mark = placemarks.first;
            final parts = [
              mark.name,
              mark.subLocality,
              mark.locality,
              mark.administrativeArea,
            ]
                .whereType<String>()
                .map((part) => part.trim())
                .where((part) => part.isNotEmpty)
                .toSet()
                .take(3);
            if (parts.isNotEmpty) placeName = parts.join('، ');
          }
          deviceResults.add({
            'device_geocoder': true,
            'display_name': placeName,
            'latitude': location.latitude,
            'longitude': location.longitude,
          });
        }
      } catch (geocoderError) {
        debugPrint('Device geocoder failed (${geocoderError.runtimeType}).');
      }
      if (!mounted || requestId != _suggestionRequestId) return;
      setState(() {
        _destSuggestions = deviceResults;
        _showDestSuggestions = true;
        _isFetchingSuggestions = false;
        _suggestionMessage = deviceResults.isEmpty
            ? geoapifyFailureMessage ??
                fallbackFailureMessage ??
                'Search is unavailable. Check your connection or choose the map point.'
            : null;
      });
    }
  }

  Future<void> _selectDestinationSuggestion(
      Map<String, dynamic> suggestion, String placeName) async {
    final requestId = ++_destinationNameRequestId;
    _destinationNameDebounce?.cancel();

    try {
      late final LatLng selectedLocation;
      var selectedName = placeName;
      if (suggestion['device_geocoder'] == true) {
        selectedLocation = LatLng(
          (suggestion['latitude'] as num).toDouble(),
          (suggestion['longitude'] as num).toDouble(),
        );
      } else {
        final geometry = suggestion['geometry'] as Map<String, dynamic>?;
        final coordinates = geometry?['coordinates'] as List<dynamic>?;
        if (coordinates == null || coordinates.length < 2) {
          throw StateError('Place result has no coordinates');
        }
        selectedLocation = LatLng(
          (coordinates[1] as num).toDouble(),
          (coordinates[0] as num).toDouble(),
        );
      }

      if (!mounted || requestId != _destinationNameRequestId) return;
      setState(() {
        _destLocation = selectedLocation;
        _destSearchController.text = selectedName;
        _showDestSuggestions = false;
        _suggestionMessage = null;
      });
      await _loadRoadRoute();
    } catch (error) {
      debugPrint('Place selection failed (${error.runtimeType}).');
      if (!mounted || requestId != _destinationNameRequestId) return;
      setState(() {
        _showDestSuggestions = true;
        _suggestionMessage = 'Could not load this place. Please try again.';
      });
    }
  }

  Future<void> _fetchTripHistoryFromFirestore() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      if (mounted) setState(() => _isLoadingHistory = false);
      return;
    }

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .collection('trips')
          .get();

      final fetchedTrips = snapshot.docs.map((doc) {
        final data = doc.data();
        return TripModel(
          id: data['id'] ?? doc.id,
          title: data['title'] ?? '',
          startLocationName: data['startLocationName'] ?? '',
          destinationName: data['destinationName'] ?? '',
          startLocation: LatLng(
            (data['startLatitude'] ?? 31.2001).toDouble(),
            (data['startLongitude'] ?? 29.9187).toDouble(),
          ),
          destinationLocation: LatLng(
            (data['destLatitude'] ?? 31.2156).toDouble(),
            (data['destLongitude'] ?? 29.9553).toDouble(),
          ),
          transportMode:
              TripModel.transportModeFromValue(data['transportMode']),
          alertRadiusMeters: (data['alertRadiusMeters'] ?? 300.0).toDouble(),
          dateTime:
              (data['dateTime'] as Timestamp?)?.toDate() ?? DateTime.now(),
          durationMinutes: data['durationMinutes'] ?? 0,
          distanceKm: (data['distanceKm'] ?? 0.0).toDouble(),
          isCompleted: data['isCompleted'] ?? (data['status'] == 'completed'),
          isStarterData: data['source'] == 'starter',
        );
      }).toList();

      if (mounted) {
        setState(() {
          _userTripHistory = fetchedTrips;
          _isLoadingHistory = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  Widget _mapControl(IconData icon, VoidCallback onPressed) => Material(
        color: AppColors.cardBg,
        elevation: 3,
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: onPressed,
          icon: Icon(icon, size: 20, color: AppColors.primary),
          visualDensity: VisualDensity.compact,
          tooltip: switch (icon) {
            Icons.add => 'Zoom in',
            Icons.remove => 'Zoom out',
            _ => 'Show my location',
          },
        ),
      );

  Widget _buildSectionHeading(String title, {String? subtitle}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: AppColors.darkNavy,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      );

  Widget _buildLocationCard() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: AppColors.darkNavy.withValues(alpha: 0.04),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Column(
              children: [
                const CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(0xFFE8F7F4),
                  child: Icon(Icons.my_location_rounded,
                      color: AppColors.accent, size: 17),
                ),
                Container(
                  width: 2,
                  height: 25,
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  color: AppColors.border,
                ),
                const CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(0xFFFFEEF1),
                  child: Icon(Icons.location_on_rounded,
                      color: AppColors.alertRed, size: 18),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'STARTING POINT',
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                  TextField(
                    controller: _startSearchController,
                    readOnly: true,
                    decoration: const InputDecoration(
                      hintText: 'Current location',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 6),
                    ),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const Divider(height: 12),
                  Text(
                    'DESTINATION',
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                  TextField(
                    controller: _destSearchController,
                    decoration: InputDecoration(
                      hintText: 'Where are you going?',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
                      suffixIcon: _isFetchingSuggestions
                          ? const Padding(
                              padding: EdgeInsets.all(10),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : null,
                    ),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600),
                    onChanged: _fetchSuggestions,
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _buildTransportChip(TransportMode mode) {
    final isSelected = _selectedTransportMode == mode;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: isSelected,
        showCheckmark: false,
        avatar: Icon(mode.icon,
            size: 17,
            color: isSelected ? Colors.white : AppColors.secondaryText),
        label: Text(mode.label),
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : AppColors.darkNavy,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.cardBg,
        side: BorderSide(
            color: isSelected ? AppColors.primary : AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        onSelected: (_) {
          setState(() => _selectedTransportMode = mode);
          _loadRoadRoute();
        },
      ),
    );
  }

  Widget _buildRadiusChip(double radius, String label) {
    final isSelected = _selectedRadiusMeters == radius;
    return ChoiceChip(
      selected: isSelected,
      showCheckmark: false,
      label: Text(label),
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : AppColors.darkNavy,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.cardBg,
      side:
          BorderSide(color: isSelected ? AppColors.primary : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      onSelected: (_) => setState(() => _selectedRadiusMeters = radius),
    );
  }

  Future<void> _handleStartTrip(
      TripRepository tripRepo, int predictedTime, double distanceKm) async {
    if (!_hasCurrentLocation) {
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

    try {
      await NotificationService.requestNotificationPermission();
    } catch (_) {
      // Foreground sound and vibration still work if notifications are denied.
    }

    final currentUser = FirebaseAuth.instance.currentUser;
    final tripId = DateTime.now().millisecondsSinceEpoch.toString();
    final startName = _startSearchController.text.trim().isEmpty
        ? 'Start Point'
        : _startSearchController.text.trim();
    final destName = _destSearchController.text.trim().isEmpty
        ? 'Destination'
        : _destSearchController.text.trim();

    final newTrip = TripModel(
      id: tripId,
      title: '$startName → $destName',
      startLocationName: startName,
      destinationName: destName,
      startLocation: _startLocation,
      destinationLocation: _destLocation,
      alertRadiusMeters: _selectedRadiusMeters,
      dateTime: DateTime.now(),
      durationMinutes: predictedTime,
      distanceKm: distanceKm,
      isCompleted: false,
      transportMode: _selectedTransportMode,
    );

    try {
      if (currentUser != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser.uid)
            .collection('trips')
            .doc(tripId)
            .set({
          'id': tripId,
          'title': newTrip.title,
          'startLocationName': startName,
          'destinationName': destName,
          'transportMode': _selectedTransportMode.name,
          'startLatitude': _startLocation.latitude,
          'startLongitude': _startLocation.longitude,
          'destLatitude': _destLocation.latitude,
          'destLongitude': _destLocation.longitude,
          'alertRadiusMeters': _selectedRadiusMeters,
          'dateTime': FieldValue.serverTimestamp(),
          'durationMinutes': predictedTime,
          'distanceKm': distanceKm,
          'isCompleted': false,
          'status': 'in_progress',
        });
      }

      final trackingStarted = await tripRepo.startTrip(newTrip);
      if (!trackingStarted) {
        throw StateError(
            'Location permission is required to start trip tracking.');
      }

      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/trip_in_progress');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Could not start the trip. Check your connection and try again.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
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
    final destination = _destSearchController.text.trim();
    if (destination.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a destination first.')),
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      final id =
          '${_selectedTransportMode.name}_${_startLocation.latitude.toStringAsFixed(5)}_${_startLocation.longitude.toStringAsFixed(5)}_${_destLocation.latitude.toStringAsFixed(5)}_${_destLocation.longitude.toStringAsFixed(5)}'
              .replaceAll('.', '_');
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('savedTrips')
          .doc(id)
          .set({
        'title': '${_startSearchController.text.trim()} → $destination',
        'startLocationName': _startSearchController.text.trim(),
        'destinationName': destination,
        'startLatitude': _startLocation.latitude,
        'startLongitude': _startLocation.longitude,
        'destLatitude': _destLocation.latitude,
        'destLongitude': _destLocation.longitude,
        'transportMode': _selectedTransportMode.name,
        'transportModeLabel': _selectedTransportMode.label,
        'alertRadiusMeters': _selectedRadiusMeters,
        'savedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Trip saved. You can find it in your profile.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save this trip. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tripRepo = Provider.of<TripRepository>(context, listen: false);

    const Distance distanceCalculator = Distance();
    final directDistanceKm = double.parse(
      (distanceCalculator.as(LengthUnit.Meter, _startLocation, _destLocation) /
              1000.0)
          .toStringAsFixed(1),
    );
    final distanceKm = double.parse(
        (_roadRoute?.distanceKm ?? directDistanceKm).toStringAsFixed(1));

    final localOnlyTrips = tripRepo.trips
        .where((trip) => !_userTripHistory.any((saved) => saved.id == trip.id));
    final combinedHistory = [..._userTripHistory, ...localOnlyTrips];
    final etaEstimate = EtaPredictionService.estimate(
      distanceKm: distanceKm > 0 ? distanceKm : 1.0,
      history: combinedHistory,
      transportMode: _selectedTransportMode,
      startLocation: _startLocation,
      destinationLocation: _destLocation,
    );
    final predictedTime = etaEstimate.minutes;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan your trip'),
        centerTitle: false,
        backgroundColor: AppColors.background,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _enter(
              0,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Where are you headed?',
                    style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: AppColors.darkNavy),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Choose your destination and we’ll keep an eye on the journey.',
                    style:
                        TextStyle(fontSize: 13, color: AppColors.secondaryText),
                  ),
                  const SizedBox(height: 18),
                  _buildLocationCard(),
                ],
              ),
            ),

            // قائمة الاقتراحات المنسدلة عند الكتابة (Autocomplete Dropdown)
            if (_showDestSuggestions)
              _enter(
                1,
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  constraints:
                      const BoxConstraints(maxHeight: 200), // التصحيح هنا
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                    boxShadow: const [
                      BoxShadow(
                          color: Colors.black12,
                          blurRadius: 6,
                          offset: Offset(0, 3))
                    ],
                  ),
                  child: _suggestionMessage != null
                      ? Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(_suggestionMessage!,
                              style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.secondaryText)),
                        )
                      : _isFetchingSuggestions
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: _destSuggestions.length +
                                  (_destSuggestions.any((suggestion) =>
                                          suggestion is Map<String, dynamic> &&
                                          suggestion['_source'] == 'geoapify')
                                      ? 1
                                      : 0),
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (ctx, index) {
                                if (index >= _destSuggestions.length &&
                                    _destSuggestions.any((suggestion) =>
                                        suggestion is Map<String, dynamic> &&
                                        suggestion['_source'] == 'geoapify')) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 8),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        'Powered by Geoapify',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.secondaryText,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                final feature = _destSuggestions[index]
                                    as Map<String, dynamic>;
                                final fromGeoapify =
                                    feature['_source'] == 'geoapify';
                                final fromDeviceGeocoder =
                                    feature['device_geocoder'] == true;
                                final properties = feature['properties']
                                        as Map<String, dynamic>? ??
                                    {};
                                final geometry = feature['geometry']
                                    as Map<String, dynamic>?;
                                final coordinates =
                                    geometry?['coordinates'] as List<dynamic>?;
                                if (!fromDeviceGeocoder &&
                                    (coordinates == null ||
                                        coordinates.length < 2)) {
                                  return const SizedBox.shrink();
                                }
                                final placeName = fromDeviceGeocoder
                                    ? (feature['display_name'] as String? ?? '')
                                    : _formatPlaceName(properties);
                                final detail = [
                                  properties['district'],
                                  properties['city'],
                                  properties['state'],
                                ]
                                    .whereType<String>()
                                    .map((part) => part.trim())
                                    .where((part) => part.isNotEmpty)
                                    .toSet()
                                    .join('، ');
                                return Material(
                                  color: AppColors.cardBg,
                                  child: ListTile(
                                    dense: true,
                                    leading: const Icon(
                                        Icons.location_on_outlined,
                                        color: AppColors.primary),
                                    title: Text(
                                      fromGeoapify || fromDeviceGeocoder
                                          ? placeName
                                          : (properties['name'] as String?) ??
                                              placeName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                    subtitle: fromGeoapify ||
                                            fromDeviceGeocoder ||
                                            detail.isEmpty
                                        ? null
                                        : Text(detail,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                    onTap: () {
                                      _selectDestinationSuggestion(
                                          feature, placeName);
                                    },
                                  ),
                                );
                              },
                            ),
                ),
              ),

            const SizedBox(height: 20),
            _enter(
              2,
              _buildSectionHeading(
                'Route preview',
                subtitle: 'Tap the map to fine-tune your destination.',
              ),
            ),
            const SizedBox(height: 10),

            // الخريطة التفاعلية
            _enter(
              2,
              Container(
                height: 290,
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.darkNavy.withValues(alpha: 0.06),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: _destLocation,
                          initialZoom: 13.0,
                          initialCameraFit: CameraFit.coordinates(
                            coordinates: [_startLocation, _destLocation],
                            padding: const EdgeInsets.all(44),
                            maxZoom: 15,
                          ),
                          onMapReady: () {
                            _mapReady = true;
                            _fitMapToTrip();
                          },
                          onTap: (tapPosition, point) {
                            setState(() {
                              _destLocation = point;
                              _destSearchController.text =
                                  'Finding place name…';
                              _showDestSuggestions = false;
                            });
                            _queueDestinationNameLookup(point);
                            _loadRoadRoute();
                          },
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.wakeride.wakeride',
                            tileProvider: NetworkTileProvider(
                              headers: {
                                'User-Agent':
                                    'WakeRide/1.0 (com.wakeride.wakeride)',
                              },
                            ),
                            errorTileCallback: (tile, error, stackTrace) {
                              debugPrint(
                                  'Map tile request failed (${error.runtimeType}).');
                            },
                          ),
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: _roadRoute?.points ??
                                    [_startLocation, _destLocation],
                                strokeWidth: 5,
                                color: AppColors.primary,
                              ),
                            ],
                          ),
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: _startLocation,
                                width: 40,
                                height: 40,
                                child: const Icon(Icons.my_location,
                                    color: AppColors.primary, size: 32),
                              ),
                              Marker(
                                point: _destLocation,
                                width: 40,
                                height: 40,
                                child: TweenAnimationBuilder<double>(
                                  key: ValueKey(
                                      '${_destLocation.latitude}_${_destLocation.longitude}'),
                                  tween: Tween(begin: 0.55, end: 1),
                                  duration: const Duration(milliseconds: 420),
                                  curve: Curves.easeOutBack,
                                  builder: (context, scale, child) =>
                                      Transform.scale(
                                    scale: scale,
                                    child: child,
                                  ),
                                  child: const Icon(
                                    Icons.location_on,
                                    color: AppColors.alertRed,
                                    size: 36,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SimpleAttributionWidget(
                            source: const Text('OpenStreetMap contributors'),
                            onTap: () => launchUrl(
                              Uri.parse(
                                  'https://www.openstreetmap.org/copyright'),
                              mode: LaunchMode.externalApplication,
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        right: 10,
                        top: 10,
                        child: Column(
                          children: [
                            _mapControl(Icons.add, () => _zoomMap(1)),
                            const SizedBox(height: 8),
                            _mapControl(Icons.remove, () => _zoomMap(-1)),
                            const SizedBox(height: 8),
                            _mapControl(Icons.my_location, () {
                              if (_mapReady) {
                                _mapController.move(_startLocation, 15);
                              }
                            }),
                          ],
                        ),
                      ),
                      if (_isLoadingRoute)
                        Positioned(
                          left: 10,
                          top: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          ),
                        ),
                      if (_geoapifyApiKey.isNotEmpty)
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: Material(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(6),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => launchUrl(
                                Uri.parse('https://www.geoapify.com/'),
                                mode: LaunchMode.externalApplication,
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 4),
                                child: Text(
                                  'Powered by Geoapify',
                                  style: TextStyle(fontSize: 10),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (!_isLoadingRoute)
                        Positioned(
                          left: 10,
                          top: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              child: Text(
                                _roadRoute != null
                                    ? 'Road route · ${_roadRoute!.distanceKm.toStringAsFixed(1)} km'
                                    : (_selectedTransportMode ==
                                                TransportMode.metro ||
                                            _selectedTransportMode ==
                                                TransportMode.tram ||
                                            _selectedTransportMode ==
                                                TransportMode.train)
                                        ? 'Direct map preview · use Google Maps for transit route'
                                        : 'Direct line · road route unavailable',
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _enter(
              3,
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _openDirectionsInGoogleMaps,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    foregroundColor: AppColors.primary,
                    backgroundColor: AppColors.cardBg,
                    side: BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15)),
                    textStyle: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Open directions in Google Maps'),
                ),
              ),
            ),
            const SizedBox(height: 24),
            _enter(4, _buildSectionHeading('How are you travelling?')),
            _enter(
              4,
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children:
                      TransportMode.values.map(_buildTransportChip).toList(),
                ),
              ),
            ),
            if (_selectedTransportMode == TransportMode.microbus)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Local microbus routes may not appear on the map.',
                  style:
                      TextStyle(fontSize: 12, color: AppColors.secondaryText),
                ),
              ),
            const SizedBox(height: 18),

            _enter(
              5,
              _buildSectionHeading(
                'When should we alert you?',
                subtitle: 'Choose how close to your stop the alert begins.',
              ),
            ),
            _enter(
              5,
              Wrap(
                spacing: 8,
                children: [
                  _buildRadiusChip(100, '100 m · Close'),
                  _buildRadiusChip(300, '300 m · Recommended'),
                  _buildRadiusChip(500, '500 m · Early'),
                ],
              ),
            ),
            const SizedBox(height: 20),

            _enter(
              6,
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1E3A8A), Color(0xFF3157B7)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.18),
                      blurRadius: 20,
                      offset: const Offset(0, 9),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.auto_awesome_rounded,
                            color: Color(0xFFB7D7FF), size: 19),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'YOUR TRIP ESTIMATE',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            etaEstimate.usesPersonalHistory
                                ? 'Personalized'
                                : etaEstimate.usesStarterData
                                    ? 'Starter data'
                                    : 'Estimated',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.12),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: _isLoadingHistory
                          ? const SizedBox(
                              key: ValueKey('eta-loading'),
                              height: 38,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            )
                          : Row(
                              key: ValueKey('$predictedTime-$distanceKm'),
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '$predictedTime',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 38,
                                    height: 1,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.only(left: 7, bottom: 5),
                                  child: Text('min',
                                      style: TextStyle(
                                          color: Colors.white70, fontSize: 14)),
                                ),
                                const SizedBox(width: 18),
                                Container(
                                  width: 1,
                                  height: 30,
                                  margin: const EdgeInsets.only(bottom: 2),
                                  color: Colors.white30,
                                ),
                                const SizedBox(width: 16),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 5),
                                  child: Text(
                                    '$distanceKm km',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      etaEstimate.usesPersonalHistory
                          ? 'Personalized using ${etaEstimate.trainingTripCount} completed ${_selectedTransportMode.label} trips.'
                          : etaEstimate.usesStarterData
                              ? 'Initial estimate from ${etaEstimate.trainingTripCount} sample journeys. Your completed trips will replace these samples.'
                              : 'Typical ${_selectedTransportMode.label} estimate · complete trips to personalize it.',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            border: Border(top: BorderSide(color: AppColors.border)),
            boxShadow: [
              BoxShadow(
                color: AppColors.darkNavy.withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: _enter(
            7,
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isSaving ? null : _savePlannedRoute,
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 56),
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: _isSaving
                        ? null
                        : () => _handleStartTrip(
                            tripRepo, predictedTime, distanceKm),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(scale: animation, child: child),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              key: ValueKey('saving'),
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Row(
                              key: ValueKey('ready'),
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.navigation_rounded, size: 18),
                                SizedBox(width: 8),
                                Text('Start trip'),
                              ],
                            ),
                    ),
                  )),
            ]),
          ),
        ),
      ),
    );
  }
}
