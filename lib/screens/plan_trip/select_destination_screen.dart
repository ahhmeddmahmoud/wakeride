import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/geocoding_service.dart';
import 'trip_setup_screen.dart';

/// Strips a leading Open Location Code (Plus Code), e.g. "WPMP+6VJ", from a
/// reverse-geocoded place name. Returns an empty string for a bare Plus Code.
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

class SelectDestinationScreen extends StatefulWidget {
  const SelectDestinationScreen(
      {super.key, this.initialTransportMode, this.pickerMode = false});

  // Picked on Home; forwarded to Trip Setup (null = Trip Setup default).
  final TransportMode? initialTransportMode;

  // When true, confirm pops with the selected place instead of opening
  // Trip Setup (used to pick a custom trip start).
  final bool pickerMode;

  @override
  State<SelectDestinationScreen> createState() =>
      _SelectDestinationScreenState();
}

class _SelectDestinationScreenState extends State<SelectDestinationScreen> {
  final geocoding.Geocoding _geocoder = geocoding.Geocoding(
    locale: const Locale('ar', 'EG'),
  );
  final TextEditingController _searchController = TextEditingController();
  final MapController _mapController = MapController();

  static const LatLng _egyptCenter = LatLng(30.0444, 31.2357); // Cairo

  List<dynamic> _suggestions = [];
  bool _showSuggestions = false;
  bool _isFetching = false;
  String? _suggestionMessage;
  Timer? _debounce;
  int _requestId = 0;

  LatLng? _selectedLocation;
  String? _selectedName;
  String? _selectedSubtitle;

  // The phone's real GPS position (blue dot). Used to show how far a
  // destination is from you, and to tell same-named places apart.
  LatLng? _myLocation;
  bool _locating = false;
  static const Distance _distance = Distance();

  @override
  void initState() {
    super.initState();
    _loadMyLocation(centerIfNoSelection: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMyLocation({
    bool recenter = false,
    bool centerIfNoSelection = false,
  }) async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _showLocationMessage('Turn on Location to see where you are.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _showLocationMessage('Allow WakeRide to use your location.');
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      final here = LatLng(position.latitude, position.longitude);
      setState(() => _myLocation = here);
      if (recenter || (centerIfNoSelection && _selectedLocation == null)) {
        try {
          _mapController.move(here, 16);
        } catch (_) {
          // Map not attached yet.
        }
      }
    } catch (error) {
      debugPrint('Location lookup failed (${error.runtimeType}).');
      _showLocationMessage('Could not get your location. Try again outside.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _showLocationMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  LatLng? _suggestionLatLng(Map<String, dynamic> suggestion) {
    try {
      if (suggestion['device_geocoder'] == true) {
        return LatLng(
          (suggestion['latitude'] as num).toDouble(),
          (suggestion['longitude'] as num).toDouble(),
        );
      }
      final geometry = suggestion['geometry'] as Map<String, dynamic>?;
      final coordinates = geometry?['coordinates'] as List<dynamic>?;
      if (coordinates == null || coordinates.length < 2) return null;
      return LatLng(
        (coordinates[1] as num).toDouble(),
        (coordinates[0] as num).toDouble(),
      );
    } catch (_) {
      return null;
    }
  }

  double? _metersFromMe(LatLng? point) {
    final here = _myLocation;
    if (here == null || point == null) return null;
    return _distance.as(LengthUnit.Meter, here, point);
  }

  String _formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  String _formatCoords(LatLng p) =>
      '${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)}';

  String _suggestionTitle(Map<String, dynamic> suggestion) {
    if (suggestion['device_geocoder'] == true) {
      return suggestion['display_name'] as String? ?? 'Place';
    }
    final properties = suggestion['properties'] as Map<String, dynamic>? ?? {};
    return (properties['name'] as String?) ??
        (properties['address_line1'] as String?) ??
        (properties['formatted'] as String?) ??
        'Place';
  }

  String _suggestionSubtitle(Map<String, dynamic> suggestion,
      {bool withDistance = true}) {
    final base = _baseSubtitle(suggestion);
    if (!withDistance) return base;
    final meters = _metersFromMe(_suggestionLatLng(suggestion));
    return meters == null ? base : '$base · ${_formatDistance(meters)} away';
  }

  String _baseSubtitle(Map<String, dynamic> suggestion) {
    if (suggestion['device_geocoder'] == true) {
      final point = _suggestionLatLng(suggestion);
      return point == null ? 'Egypt' : _formatCoords(point);
    }
    final properties = suggestion['properties'] as Map<String, dynamic>? ?? {};
    final parts = [
      properties['district'] ?? properties['suburb'],
      properties['city'] ?? properties['state'],
      properties['country'],
    ]
        .whereType<String>()
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toSet()
        .take(2);
    return parts.isEmpty ? 'Egypt' : parts.join(', ');
  }

  void _fetchSuggestions(String input) {
    _debounce?.cancel();
    final query = input.trim();
    if (query.length < 2) {
      _requestId++;
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
        _isFetching = false;
        _suggestionMessage = null;
      });
      return;
    }

    final requestId = ++_requestId;
    setState(() {
      _isFetching = true;
      _showSuggestions = false;
      _suggestionMessage = null;
    });
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _requestPlaceSuggestions(query, requestId);
    });
  }

  Future<void> _requestPlaceSuggestions(String query, int requestId) async {
    String? failureMessage;
    if (GeocodingService.geoapifyApiKey.isNotEmpty) {
      final result = await GeocodingService.geoapifyAutocomplete(query);
      if (!mounted || requestId != _requestId) return;
      final predictions = result.predictions;
      if (predictions != null) {
        setState(() {
          _suggestions = predictions;
          _showSuggestions = true;
          _isFetching = false;
          _suggestionMessage = predictions.isEmpty
              ? 'No places found in Egypt. Try another name.'
              : null;
        });
        return;
      }
      failureMessage = result.failureMessage ??
          'Geoapify search is unavailable. Check your connection or API key.';
    }

    // Fallback: Photon (OpenStreetMap). NOTE: no `lang` parameter -
    // Photon returns an empty feature set for lang=ar, which silently
    // killed every search before.
    final uri = Uri.https('photon.komoot.io', '/api', {
      'q': query,
      'limit': '8',
      'countrycode': 'EG',
    });
    List<dynamic> features = const [];
    var photonFailed = false;
    try {
      final response = await http.get(uri, headers: {
        'User-Agent': 'WakeRide/1.0 (com.wakeride.wakeride)',
      }).timeout(const Duration(seconds: 8));
      if (!mounted || requestId != _requestId) return;
      if (response.statusCode != 200) {
        throw const FormatException('Fallback place search failed.');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      features = data['features'] as List<dynamic>? ?? [];
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      photonFailed = true;
      debugPrint('Photon search failed (${error.runtimeType}).');
    }

    if (features.isNotEmpty) {
      setState(() {
        _suggestions = features;
        _showSuggestions = true;
        _isFetching = false;
        _suggestionMessage = null;
      });
      return;
    }

    // Photon found nothing or failed: last resort, the device geocoder.
    var deviceResults = <Map<String, dynamic>>[];
    try {
      final locations = await _geocoder.locationFromAddress('$query, Egypt');
      for (final location in locations.take(6)) {
        if (!GeocodingService.isInEgypt(
            location.latitude, location.longitude)) {
          continue;
        }
        deviceResults.add({
          'device_geocoder': true,
          'display_name': query,
          'latitude': location.latitude,
          'longitude': location.longitude,
        });
      }
    } catch (geocoderError) {
      debugPrint('Device geocoder failed (${geocoderError.runtimeType}).');
    }
    if (!mounted || requestId != _requestId) return;
    if (_myLocation != null) {
      deviceResults.sort((a, b) => (_metersFromMe(_suggestionLatLng(a)) ??
              double.infinity)
          .compareTo(_metersFromMe(_suggestionLatLng(b)) ?? double.infinity));
    }
    setState(() {
      _suggestions = deviceResults;
      _showSuggestions = true;
      _isFetching = false;
      _suggestionMessage = deviceResults.isNotEmpty
          ? null
          : photonFailed
              ? failureMessage ??
                  'Search is unavailable. Check your connection and try again.'
              : 'No places found in Egypt. Try another name.';
    });
  }

  void _onSearchChanged(String value) {
    _fetchSuggestions(value);
  }

  void _selectSuggestion(Map<String, dynamic> suggestion) {
    try {
      late final LatLng selectedLocation;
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

      FocusScope.of(context).unfocus();
      setState(() {
        _selectedLocation = selectedLocation;
        _selectedName = _suggestionTitle(suggestion);
        _selectedSubtitle =
            _suggestionSubtitle(suggestion, withDistance: false);
        _searchController.text = _selectedName!;
        _showSuggestions = false;
        _suggestionMessage = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _mapController.move(selectedLocation, 14.5);
        } catch (_) {
          // Map not attached yet; it opens centered on the selection anyway.
        }
      });
    } catch (error) {
      debugPrint('Place selection failed (${error.runtimeType}).');
      setState(() {
        _showSuggestions = true;
        _suggestionMessage = 'Could not load this place. Please try again.';
      });
    }
  }

  void _onMapTap(LatLng point) {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedLocation = point;
      _selectedName = 'Pinned location';
      _selectedSubtitle = _formatCoords(point);
      _searchController.clear();
      _suggestions = [];
      _showSuggestions = false;
      _suggestionMessage = null;
      _isFetching = false;
    });
    unawaited(_lookupPinnedName(point));
  }

  /// Replaces "Pinned location" with the street or area name when one is
  /// found. Keeps the generic name if the lookup fails or finds nothing.
  Future<void> _lookupPinnedName(LatLng point) async {
    String found = '';
    try {
      final properties =
          await GeocodingService.geoapifyReverseProperties(point);
      if (properties != null) {
        found = <String?>[
          properties['name'] as String?,
          properties['address_line1'] as String?,
          properties['formatted'] as String?,
        ].whereType<String>().map(_dropPlusCode).firstWhere(
              (part) => part.isNotEmpty,
              orElse: () => '',
            );
      }
    } catch (error) {
      debugPrint('Reverse lookup failed (${error.runtimeType}).');
    }
    if (found.isEmpty) {
      // No Geoapify key or no result: try Photon (OpenStreetMap), which
      // needs no key.
      try {
        final properties =
            await GeocodingService.photonReverseProperties(point);
        if (properties != null) {
          found = <String?>[
            (properties['name'] as String?) ??
                (properties['street'] as String?),
            properties['district'] as String?,
            properties['city'] as String?,
          ]
              .whereType<String>()
              .map(_dropPlusCode)
              .where((part) => part.isNotEmpty)
              .toSet()
              .take(2)
              .join('، ');
        }
      } catch (error) {
        debugPrint('Photon reverse lookup failed (${error.runtimeType}).');
      }
    }
    if (found.isEmpty) {
      try {
        final placemarks = await _geocoder.placemarkFromCoordinates(
          point.latitude,
          point.longitude,
        );
        if (placemarks.isNotEmpty) {
          final mark = placemarks.first;
          found = [mark.name, mark.subLocality, mark.locality]
              .whereType<String>()
              .map(_dropPlusCode)
              .where((part) => part.isNotEmpty)
              .toSet()
              .take(2)
              .join('، ');
        }
      } catch (error) {
        debugPrint('Device reverse lookup failed (${error.runtimeType}).');
      }
    }
    if (!mounted || found.isEmpty) return;
    // Ignore the answer if the person has tapped somewhere else meanwhile.
    final current = _selectedLocation;
    if (current == null ||
        current.latitude != point.latitude ||
        current.longitude != point.longitude) {
      return;
    }
    setState(() => _selectedName = found);
  }

  void _confirmDestination() {
    final location = _selectedLocation;
    final name = _selectedName;
    if (location == null || name == null) return;

    if (widget.pickerMode) {
      Navigator.pop(context, <String, dynamic>{
        'name': name,
        'subtitle': _selectedSubtitle,
        'latitude': location.latitude,
        'longitude': location.longitude,
      });
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TripSetupScreen(
          destinationName: name,
          destinationSubtitle: _selectedSubtitle,
          destinationLocation: location,
          initialTransportMode: widget.initialTransportMode,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final hasSelection = _selectedLocation != null;
    final shadow = [
      BoxShadow(
        color: Colors.black.withAlpha(20),
        blurRadius: 16,
        offset: const Offset(0, 4),
      ),
    ];

    final surface = AppColors.isDarkMode ? AppColors.cardBg : Colors.white;

    return Scaffold(
      resizeToAvoidBottomInset: false, // map stays put behind the keyboard
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // 1. Full-screen map behind everything
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _selectedLocation ?? _egyptCenter,
                initialZoom: _selectedLocation != null ? 14.5 : 12.0,
                onTap: (_, point) => _onMapTap(point),
              ),
              children: [
                // Esri Gray Canvas (light / dark) follows the app theme.
                TileLayer(
                  urlTemplate: AppColors.isDarkMode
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
                if (_myLocation != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _myLocation!,
                        width: 46,
                        height: 46,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: AppColors.primary, width: 3),
                            boxShadow: shadow,
                          ),
                          child: const Icon(Icons.directions_bus_rounded,
                              color: AppColors.lightPrimary, size: 24),
                        ),
                      ),
                    ],
                  ),
                if (_selectedLocation != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _selectedLocation!,
                        width: 220,
                        height: 136,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            for (final ring in const [(76.0, 0.12), (58.0, 0.24)])
                              Container(
                                width: ring.$1,
                                height: ring.$1,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.alert
                                      .withValues(alpha: ring.$2),
                                ),
                              ),
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.alert,
                                border:
                                    Border.all(color: Colors.white, width: 3),
                              ),
                              child: const Icon(
                                  Icons.notifications_active_rounded,
                                  color: Colors.white,
                                  size: 20),
                            ),
                            Positioned(
                              top: 0,
                              child: Container(
                                constraints:
                                    const BoxConstraints(maxWidth: 220),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(10),
                                  boxShadow: shadow,
                                ),
                                child: Text(
                                  _selectedName ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textScaler: TextScaler.noScaling,
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.darkNavy),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                if (!hasSelection)
                  MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1,
                  child: SimpleAttributionWidget(
                    source: Text(
                      'Esri, © OpenStreetMap contributors',
                      style: TextStyle(
                          color: AppColors.secondaryText, fontSize: 11),
                    ),
                    backgroundColor: AppColors.cardBg.withValues(alpha: 0.8),
                    onTap: () => launchUrl(
                      Uri.parse('https://www.openstreetmap.org/copyright'),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Floating back button + search bar + results card
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: shadow,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Back',
                            onPressed: () => Navigator.maybePop(context),
                            constraints: const BoxConstraints.tightFor(
                                width: 52, height: 52),
                            icon: Icon(Icons.arrow_back_ios_new_rounded,
                                size: 18, color: AppColors.darkNavy),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              onChanged: _onSearchChanged,
                              decoration: InputDecoration(
                                hintText:
                                    'Search destination, e.g. Ramses Station',
                                hintStyle: TextStyle(
                                    color: AppColors.secondaryText,
                                    fontSize: 15),
                                suffixIcon: _isFetching
                                    ? const Padding(
                                        padding: EdgeInsets.all(12),
                                        child: SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2),
                                        ),
                                      )
                                    : _searchController.text.isNotEmpty
                                        ? IconButton(
                                            icon: Icon(Icons.close_rounded,
                                                color: AppColors.secondaryText),
                                            onPressed: () {
                                              _searchController.clear();
                                              _onSearchChanged('');
                                            },
                                          )
                                        : null,
                                // The white bar is the field: no theme fill.
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 18),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_showSuggestions) ...[
                      const SizedBox(height: 8),
                      Container(
                        constraints: BoxConstraints(
                          // Leave room for the keyboard on short screens.
                          maxHeight: (MediaQuery.sizeOf(context).height * 0.35)
                              .clamp(120.0, 280.0),
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.cardBg,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: shadow,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _suggestionMessage != null
                            ? Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  _suggestionMessage!,
                                  style: TextStyle(
                                      color: AppColors.secondaryText,
                                      fontSize: 13),
                                ),
                              )
                            : ListView.separated(
                                padding: EdgeInsets.zero,
                                shrinkWrap: true,
                                itemCount: _suggestions.length,
                                separatorBuilder: (_, __) =>
                                    Divider(height: 1, color: AppColors.border),
                                itemBuilder: (context, index) {
                                  final suggestion = _suggestions[index]
                                      as Map<String, dynamic>;
                                  return ListTile(
                                    dense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 2),
                                    leading: Icon(Icons.location_on_rounded,
                                        color: AppColors.alert),
                                    title: Text(
                                      _suggestionTitle(suggestion),
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14,
                                          color: AppColors.darkNavy),
                                    ),
                                    subtitle: Text(
                                      _suggestionSubtitle(suggestion),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.secondaryText),
                                    ),
                                    onTap: () => _selectSuggestion(suggestion),
                                  );
                                },
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // 2b. My-location button
          if (!hasSelection)
          Positioned(
            right: 16,
            bottom: 32,
            child: SafeArea(
              child: Semantics(
                  button: true,
                  label: 'My location',
                  child: GestureDetector(
                    onTap: () => _loadMyLocation(recenter: true),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: shadow,
                      ),
                      child: _locating
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(Icons.my_location_rounded,
                              color: AppColors.primaryInk),
                    ),
                  )),
            ),
          ),

          // 3. Bottom panel slides up when a place is selected
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !hasSelection,
              child: AnimatedSlide(
                offset: hasSelection ? Offset.zero : const Offset(0, 1.1),
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                child: Container(
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(28)),
                    boxShadow: shadow,
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.isDarkMode
                                  ? AppColors.background
                                  : AppColors.cardBg,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.location_on_outlined,
                                    color: AppColors.alert, size: 24),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _selectedName ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.darkNavy,
                                        ),
                                      ),
                                      Text(
                                        _selectedSubtitle ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.secondaryText,
                                        ),
                                      ),
                                      if (_metersFromMe(_selectedLocation) !=
                                          null)
                                        Text(
                                          '${_formatDistance(_metersFromMe(_selectedLocation)!)} from your location',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.primaryInk,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: OutlinedButton(
                              onPressed: () => _loadMyLocation(recenter: true),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primaryInk,
                                side: BorderSide(
                                    color: AppColors.primaryInk, width: 1.5),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                              child: _locating
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Text(
                                      'My location',
                                      style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed:
                                  hasSelection ? _confirmDestination : null,
                              child: const Text('Confirm Destination'),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => launchUrl(
                              Uri.parse(
                                  'https://www.openstreetmap.org/copyright'),
                              mode: LaunchMode.externalApplication,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                'Esri, © OpenStreetMap contributors',
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.secondaryText),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
