import '../models/trip_model.dart';

/// Clearly marked synthetic examples for the first ETA estimate only.
/// Actual completed trips replace these samples once the user has enough data.
class StarterEtaData {
  static const _examples = <TransportMode, List<(double, int)>>{
    TransportMode.metro: [(4, 12), (8, 23), (15, 40), (25, 65), (35, 92)],
    TransportMode.microbus: [(3, 12), (7, 23), (12, 38), (20, 58), (30, 84)],
    TransportMode.bus: [(3, 16), (7, 31), (12, 52), (20, 80), (30, 115)],
    TransportMode.tram: [(2, 10), (5, 20), (8, 32), (12, 45), (18, 64)],
    TransportMode.train: [(15, 23), (30, 45), (60, 83), (100, 130), (150, 185)],
    TransportMode.other: [(3, 14), (8, 28), (15, 48), (25, 75), (40, 115)],
  };

  static List<Map<String, dynamic>> firestoreDocuments() {
    final documents = <Map<String, dynamic>>[];
    for (final entry in _examples.entries) {
      for (var index = 0; index < entry.value.length; index++) {
        final (distanceKm, durationMinutes) = entry.value[index];
        final id = 'starter_${entry.key.name}_${index + 1}';
        // Synthetic coordinates are deliberately outside Greater Cairo to
        // prevent them from being mistaken for an actual repeated local route.
        final startLatitude = 25.0 + (index * 0.12);
        final startLongitude = 28.0 + (index * 0.16);
        documents.add({
          'id': id,
          'title': 'Starter sample · ${entry.key.label} · $distanceKm km',
          'startLocationName': 'Starter data (sample)',
          'destinationName': 'Starter data (sample)',
          'transportMode': entry.key.name,
          'startLatitude': startLatitude,
          'startLongitude': startLongitude,
          'destLatitude': startLatitude + 0.05,
          'destLongitude': startLongitude + 0.05,
          'alertRadiusMeters': 300.0,
          'dateTime': DateTime.utc(2000, 1, index + 1),
          'durationMinutes': durationMinutes,
          'distanceKm': distanceKm,
          'isCompleted': true,
          'status': 'completed',
          'source': 'starter',
        });
      }
    }
    return documents;
  }
}
