import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:wakeride/data/models/trip_model.dart';
import 'package:wakeride/data/services/routing_service.dart';

void main() {
  test('parses Geoapify route and requests bus mode', () async {
    Uri? requestedUri;
    final client = MockClient((request) async {
      requestedUri = request.url;
      return http.Response(
          jsonEncode({
            'features': [
              {
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [31.0, 30.0],
                    [31.1, 30.1]
                  ],
                },
                'properties': {'distance': 12000, 'time': 2400},
              }
            ]
          }),
          200);
    });
    final route = await RoutingService.getRoadRoute(
      start: const LatLng(30, 31),
      destination: const LatLng(30.1, 31.1),
      transportMode: TransportMode.bus,
      apiKey: 'test-key',
      client: client,
    );
    expect(requestedUri?.host, 'api.geoapify.com');
    expect(requestedUri?.queryParameters['mode'], 'bus');
    expect(route?.points, [const LatLng(30, 31), const LatLng(30.1, 31.1)]);
    expect(route?.distanceKm, 12);
    expect(route?.durationMinutes, 40);
    client.close();
  });

  test('falls back to OSRM when Geoapify rejects the key', () async {
    final client = MockClient((request) async {
      if (request.url.host == 'api.geoapify.com') return http.Response('', 401);
      return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'geometry': {
                  'coordinates': [
                    [31.0, 30.0],
                    [31.1, 30.1]
                  ],
                },
                'distance': 9000,
                'duration': 1800,
              }
            ]
          }),
          200);
    });
    final route = await RoutingService.getRoadRoute(
      start: const LatLng(30, 31),
      destination: const LatLng(30.1, 31.1),
      apiKey: 'bad-key',
      client: client,
    );
    expect(route?.distanceKm, 9);
    expect(route?.durationMinutes, 30);
    client.close();
  });

  test('returns null when route providers return malformed responses',
      () async {
    final client = MockClient((_) async => http.Response('{broken', 200));
    final route = await RoutingService.getRoadRoute(
      start: const LatLng(30, 31),
      destination: const LatLng(30.1, 31.1),
      apiKey: 'test-key',
      client: client,
    );
    expect(route, isNull);
    client.close();
  });
}
