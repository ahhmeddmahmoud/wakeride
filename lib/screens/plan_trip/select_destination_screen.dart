import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/trip_model.dart';
import '../../data/metro_stations.dart';
import 'trip_setup_screen.dart';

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
  static const String _geoapifyApiKey =
      String.fromEnvironment('GEOAPIFY_API_KEY');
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

  // Metro station picker (active only when arriving with Metro selected)
  MetroStation? _startStation;
  bool _stationMode = true; // Metro Stations tab vs Map Search tab
  bool _pickingStart = false; // From chip armed vs To chip armed
  bool _stationCardHidden = false; // collapse list after destination picked

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  String _suggestionTitle(Map<String, dynamic> suggestion) {
    if (suggestion['device_geocoder'] == true) {
      return suggestion['display_name'] as String? ?? 'Place';
    }
    final properties =
        suggestion['properties'] as Map<String, dynamic>? ?? {};
    return (properties['name'] as String?) ??
        (properties['address_line1'] as String?) ??
        (properties['formatted'] as String?) ??
        'Place';
  }

  String _suggestionSubtitle(Map<String, dynamic> suggestion) {
    if (suggestion['device_geocoder'] == true) return 'Egypt';
    final properties =
        suggestion['properties'] as Map<String, dynamic>? ?? {};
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
        if (!mounted || requestId != _requestId) return;
        if (response.statusCode != 200) {
          failureMessage = switch (response.statusCode) {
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
          _suggestions = predictions;
          _showSuggestions = true;
          _isFetching = false;
          _suggestionMessage = predictions.isEmpty
              ? 'No places found in Egypt. Try another name.'
              : null;
        });
        return;
      } catch (error) {
        if (!mounted || requestId != _requestId) return;
        failureMessage ??=
            'Geoapify search is unavailable. Check your connection or API key.';
        debugPrint('Geoapify search failed (${error.runtimeType}).');
      }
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
        if (location.latitude < 22 ||
            location.latitude > 32.2 ||
            location.longitude < 24.5 ||
            location.longitude > 36.9) {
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

  bool get _isMetro => widget.initialTransportMode == TransportMode.metro;

  void _onSearchChanged(String value) {
    if (_isMetro && _stationMode) {
      // Station list filters live; reopen it if it was collapsed.
      setState(() => _stationCardHidden = false);
    } else {
      _fetchSuggestions(value);
    }
  }

  List<MetroStation> get _filteredStations {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return cairoMetroStations;
    return cairoMetroStations
        .where((station) =>
            station.nameEn.toLowerCase().contains(query) ||
            station.nameAr.contains(query))
        .toList();
  }

  void _selectStation(MetroStation station) {
    FocusScope.of(context).unfocus();
    if (_pickingStart) {
      setState(() {
        _startStation = station;
        _pickingStart = false;
        _searchController.clear();
      });
      return;
    }
    setState(() {
      _selectedLocation = station.location;
      _selectedName = station.nameAr;
      _selectedSubtitle =
          'Line ${station.lines.join(' + ')} - Cairo Metro';
      _stationCardHidden = true;
      _showSuggestions = false;
      _suggestionMessage = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _mapController.move(station.location, 14.5);
      } catch (_) {
        // Map not attached yet; it opens centered on the selection anyway.
      }
    });
  }

  Widget _toggleTab(
      String label, IconData icon, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 15,
                color: active ? Colors.white : AppColors.secondaryText),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : AppColors.secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _endpointButton({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.secondary : AppColors.background,
          borderRadius: BorderRadius.circular(10),
          border:
              Border.all(color: active ? AppColors.primary : AppColors.border),
        ),
        child: Row(
          children: [
            Icon(icon,
                size: 16,
                color: active ? AppColors.primary : AppColors.secondaryText),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? AppColors.primary : AppColors.darkNavy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _stationTiles(List<MetroStation> stations) {
    final tiles = <Widget>[];
    final grouped = _searchController.text.trim().isEmpty;
    int? currentLine;
    for (final station in stations) {
      final line = station.lines.first;
      if (grouped && line != currentLine) {
        currentLine = line;
        tiles.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Color(cairoMetroLineColors[line]!),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Line $line',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        );
      }
      tiles.add(
        ListTile(
          dense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          leading: Icon(Icons.subway_rounded,
              color: Color(cairoMetroLineColors[station.lines.first]!)),
          title: Text(
            station.nameAr,
            style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: AppColors.darkNavy),
          ),
          subtitle: Text(
            station.nameEn,
            style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
          ),
          trailing: station.isInterchange
              ? Text(
                  station.lines.map((line) => 'L$line').join('\u00B7'),
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.secondaryText),
                )
              : null,
          onTap: () => _selectStation(station),
        ),
      );
    }
    if (stations.isEmpty) {
      tiles.add(
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'No station matches this name.',
            style: TextStyle(color: AppColors.secondaryText, fontSize: 13),
          ),
        ),
      );
    }
    return tiles;
  }

  Widget _buildMetroArea(List<BoxShadow> shadow) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Stations / Map Search toggle
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
            boxShadow: shadow,
          ),
          child: Row(
            children: [
              Expanded(
                child: _toggleTab('Metro Stations', Icons.subway_rounded,
                    _stationMode, () {
                  setState(() => _stationMode = true);
                }),
              ),
              Expanded(
                child: _toggleTab('Map Search', Icons.map_outlined,
                    !_stationMode, () {
                  setState(() => _stationMode = false);
                }),
              ),
            ],
          ),
        ),
        if (_stationMode) ...[
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 330),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
              boxShadow: shadow,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // From / To selector
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      Expanded(
                        child: _endpointButton(
                          icon: _startStation == null
                              ? Icons.my_location_rounded
                              : Icons.subway_rounded,
                          label:
                              _startStation?.nameAr ?? 'Current location',
                          active: _pickingStart,
                          onTap: () => setState(() {
                            _pickingStart = true;
                            _stationCardHidden = false;
                          }),
                        ),
                      ),
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(Icons.arrow_forward_rounded,
                            size: 16, color: AppColors.secondaryText),
                      ),
                      Expanded(
                        child: _endpointButton(
                          icon: Icons.location_on_rounded,
                          label: _selectedName ?? 'Destination',
                          active: !_pickingStart,
                          onTap: () => setState(() {
                            _pickingStart = false;
                            _stationCardHidden = false;
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!_stationCardHidden) ...[
                  Divider(height: 1, color: AppColors.border),
                  Flexible(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      children: [
                        if (_pickingStart)
                          ListTile(
                            dense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 2),
                            leading: const Icon(
                                Icons.my_location_rounded,
                                color: AppColors.primary),
                            title: Text(
                              'My current location (GPS)',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: AppColors.primary),
                            ),
                            onTap: () => setState(() {
                              _startStation = null;
                              _pickingStart = false;
                              _searchController.clear();
                            }),
                          ),
                        ..._stationTiles(_filteredStations),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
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
        _selectedSubtitle = _suggestionSubtitle(suggestion);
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
          initialStartName: _startStation?.nameAr,
          initialStartLocation: _startStation?.location,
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
                onTap: (_, __) => FocusScope.of(context).unfocus(),
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.wakeride.wakeride',
                  tileProvider: NetworkTileProvider(
                    headers: {
                      'User-Agent': 'WakeRide/1.0 (com.wakeride.wakeride)',
                    },
                  ),
                ),
                if (_selectedLocation != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _selectedLocation!,
                        width: 220,
                        height: 84,
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.cardBg,
                                borderRadius: BorderRadius.circular(10),
                                border:
                                    Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.location_on_rounded,
                                      color: AppColors.alertRed, size: 14),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      _selectedName ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.darkNavy),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.location_on_rounded,
                                color: AppColors.alertRed, size: 34),
                          ],
                        ),
                      ),
                    ],
                  ),
                SimpleAttributionWidget(
                  source: const Text('OpenStreetMap contributors'),
                  onTap: () => launchUrl(
                    Uri.parse('https://www.openstreetmap.org/copyright'),
                    mode: LaunchMode.externalApplication,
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
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.maybePop(context),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                            boxShadow: shadow,
                          ),
                          child: Icon(Icons.arrow_back_ios_new_rounded,
                              size: 18, color: AppColors.darkNavy),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                            boxShadow: shadow,
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            decoration: InputDecoration(
                              hintText: _isMetro && _stationMode
                                  ? 'Search metro stations'
                                  : 'Search destination, e.g. Ramses Station',
                              hintStyle: TextStyle(
                                  color: AppColors.secondaryText,
                                  fontSize: 14),
                              prefixIcon: const Icon(Icons.search_rounded,
                                  color: AppColors.primary),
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
                                              color:
                                                  AppColors.secondaryText),
                                          onPressed: () {
                                            _searchController.clear();
                                            _onSearchChanged('');
                                          },
                                        )
                                      : null,
                              border: InputBorder.none,
                              contentPadding:
                                  const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 13),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_isMetro) ...[
                    const SizedBox(height: 8),
                    _buildMetroArea(shadow),
                  ],
                  if (_showSuggestions && !(_isMetro && _stationMode)) ...[
                    const SizedBox(height: 8),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 280),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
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
                              separatorBuilder: (_, __) => Divider(
                                  height: 1, color: AppColors.border),
                              itemBuilder: (context, index) {
                                final suggestion = _suggestions[index]
                                    as Map<String, dynamic>;
                                return ListTile(
                                  dense: true,
                                  contentPadding:
                                      const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 2),
                                  leading: const Icon(
                                      Icons.location_on_rounded,
                                      color: AppColors.alertRed),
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
                                  onTap: () =>
                                      _selectSuggestion(suggestion),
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

          // 3. Bottom confirm card slides up when a place is selected
          Positioned(
            left: 16,
            right: 16,
            bottom: 0,
            child: SafeArea(
              child: AnimatedSlide(
                offset: hasSelection ? Offset.zero : const Offset(0, 1.4),
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                child: AnimatedOpacity(
                  opacity: hasSelection ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                      boxShadow: shadow,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.location_on_rounded,
                                color: AppColors.alertRed, size: 26),
                            const SizedBox(width: 10),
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
                                  const SizedBox(height: 2),
                                  Text(
                                    _selectedSubtitle ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: hasSelection
                                ? _confirmDestination
                                : null,
                            child: const Text('Confirm Destination'),
                          ),
                        ),
                      ],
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
