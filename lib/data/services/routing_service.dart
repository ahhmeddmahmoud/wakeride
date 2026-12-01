import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../models/trip_model.dart';

class RoadRoute {
  const RoadRoute({
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
  });

  final List<LatLng> points;
  final double distanceKm;
  final int durationMinutes;
}

class RoutingService {
  static const String _geoapifyApiKey =
      String.fromEnvironment('GEOAPIFY_API_KEY');

  static Future<RoadRoute?> getRoadRoute({
    required LatLng start,
    required LatLng destination,
    TransportMode transportMode = TransportMode.bus,
    http.Client? client,
    String? apiKey,
  }) async {
    final key = apiKey ?? _geoapifyApiKey;
    if (key.isNotEmpty) {
      final route = await _getGeoapifyRoute(
        start,
        destination,
        key,
        transportMode,
        client,
      );
      if (route != null) return route;
    }

    return _getOsrmRoute(start, destination, client);
  }

  static Future<RoadRoute?> _getGeoapifyRoute(
    LatLng start,
    LatLng destination,
    String apiKey,
    TransportMode transportMode,
    http.Client? client,
  ) async {
    final uri = Uri.https('api.geoapify.com', '/v1/routing', {
      'waypoints':
          '${start.latitude},${start.longitude}|${destination.latitude},${destination.longitude}',
      'mode': transportMode == TransportMode.bus ? 'bus' : 'drive',
      'units': 'metric',
      'apiKey': apiKey,
    });
    try {
      final response =
          await _get(client, uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List<dynamic>?;
      if (features == null || features.isEmpty) return null;
      final feature = features.first as Map<String, dynamic>;
      final geometry = feature['geometry'] as Map<String, dynamic>;
      final rawCoordinates = geometry['coordinates'] as List<dynamic>;
      final coordinateLines =
          geometry['type'] == 'LineString' ? [rawCoordinates] : rawCoordinates;
      final points = coordinateLines
          .expand((line) => line as List<dynamic>)
          .map((coordinate) => LatLng(
                (coordinate[1] as num).toDouble(),
                (coordinate[0] as num).toDouble(),
              ))
          .toList(growable: false);
      if (points.length < 2) return null;
      final properties = feature['properties'] as Map<String, dynamic>;
      return RoadRoute(
        points: points,
        distanceKm: (properties['distance'] as num).toDouble() / 1000,
        durationMinutes: ((properties['time'] as num).toDouble() / 60).ceil(),
      );
    } catch (error) {
      debugPrint('Geoapify route request failed (${error.runtimeType}).');
      return null;
    }
  }

  static Future<RoadRoute?> _getOsrmRoute(
    LatLng start,
    LatLng destination,
    http.Client? client,
  ) async {
    final uri = Uri.https(
      'router.project-osrm.org',
      '/route/v1/driving/${start.longitude},${start.latitude};'
          '${destination.longitude},${destination.latitude}',
      {
        'overview': 'full',
        'geometries': 'geojson',
        'steps': 'false',
      },
    );

    try {
      final response = await _get(client, uri, headers: {
        'User-Agent': 'WakeRide/1.0 (com.wakeride.wakeride)',
      }).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['code'] != 'Ok') return null;
      final routes = data['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return null;

      final route = routes.first as Map<String, dynamic>;
      final geometry = route['geometry'] as Map<String, dynamic>;
      final coordinates = geometry['coordinates'] as List<dynamic>;
      final points = coordinates
          .map((coordinate) => LatLng(
                (coordinate[1] as num).toDouble(),
                (coordinate[0] as num).toDouble(),
              ))
          .toList(growable: false);
      if (points.length < 2) return null;

      return RoadRoute(
        points: points,
        distanceKm: ((route['distance'] as num).toDouble() / 1000),
        durationMinutes: ((route['duration'] as num).toDouble() / 60).ceil(),
      );
    } catch (error) {
      debugPrint('Fallback route request failed (${error.runtimeType}).');
      return null;
    }
  }

  static Future<http.Response> _get(
    http.Client? client,
    Uri uri, {
    Map<String, String>? headers,
  }) =>
      client == null
          ? http.get(uri, headers: headers)
          : client.get(uri, headers: headers);
}
