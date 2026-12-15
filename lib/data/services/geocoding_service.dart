import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Strips a leading Open Location Code (Plus Code), e.g. "WPMP+6VJ", from a
/// reverse-geocoded place name and returns the readable remainder. Returns an
/// empty string when the text was only a Plus Code.
String dropPlusCode(String text) {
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

/// Result of a Geoapify autocomplete request.
///
/// [predictions] is set on success. On a failure with a known HTTP status,
/// [failureMessage] explains it. When the request itself failed (network,
/// parsing) both are null and the caller shows its generic message.
class GeoapifySearchResult {
  const GeoapifySearchResult({this.predictions, this.failureMessage});

  final List<Map<String, dynamic>>? predictions;
  final String? failureMessage;
}

/// Shared Geoapify / Photon helpers used by the trip planning screens.
class GeocodingService {
  static const String geoapifyApiKey =
      String.fromEnvironment('GEOAPIFY_API_KEY');

  /// Geoapify place autocomplete limited to Egypt.
  static Future<GeoapifySearchResult> geoapifyAutocomplete(String query) async {
    String? failureMessage;
    try {
      final uri = Uri.https('api.geoapify.com', '/v1/geocode/autocomplete', {
        'text': query,
        'lang': 'ar',
        'limit': '6',
        'filter': 'countrycode:eg',
        'format': 'geojson',
        'apiKey': geoapifyApiKey,
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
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
      return GeoapifySearchResult(predictions: predictions);
    } catch (error) {
      debugPrint('Geoapify search failed (${error.runtimeType}).');
      return GeoapifySearchResult(failureMessage: failureMessage);
    }
  }

  /// Geoapify reverse geocoding. Returns the `properties` of the first
  /// feature, or null when there is no key, no result or the request failed.
  static Future<Map<String, dynamic>?> geoapifyReverseProperties(
      LatLng location) async {
    if (geoapifyApiKey.isEmpty) return null;
    final uri = Uri.https('api.geoapify.com', '/v1/geocode/reverse', {
      'lat': location.latitude.toString(),
      'lon': location.longitude.toString(),
      'lang': 'ar',
      'format': 'geojson',
      'apiKey': geoapifyApiKey,
    });
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List<dynamic>?;
      if (features == null || features.isEmpty) return null;
      return (features.first as Map<String, dynamic>)['properties']
              as Map<String, dynamic>? ??
          {};
    } catch (error) {
      debugPrint('Geoapify reverse geocoding failed (${error.runtimeType}).');
      return null;
    }
  }

  /// Photon reverse geocoding (OpenStreetMap). Returns the first feature's
  /// `properties`, or null on no result. Throws on request/parsing errors so
  /// each caller keeps its own error log.
  static Future<Map<String, dynamic>?> photonReverseProperties(
      LatLng location) async {
    final uri = Uri.https('photon.komoot.io', '/reverse', {
      'lat': location.latitude.toString(),
      'lon': location.longitude.toString(),
      'lang': 'ar',
    });
    final response = await http.get(uri, headers: {
      'User-Agent': 'WakeRide/1.0 (com.wakeride.wakeride)',
    }).timeout(const Duration(seconds: 7));
    if (response.statusCode != 200) return null;
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final features = data['features'] as List<dynamic>?;
    if (features == null || features.isEmpty) return null;
    return (features.first as Map<String, dynamic>)['properties']
        as Map<String, dynamic>;
  }

  /// True when the coordinates fall inside Egypt's bounding box.
  static bool isInEgypt(double latitude, double longitude) =>
      latitude >= 22 &&
      latitude <= 32.2 &&
      longitude >= 24.5 &&
      longitude <= 36.9;
}
