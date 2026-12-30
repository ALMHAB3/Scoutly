import '../api/api_client.dart';

/// Ways along the road network.
class RoadRoutesRepository {
  const RoadRoutesRepository();

  /// The way through [points] (latitude and longitude, in travel order).
  /// Null when it is not known, so callers can keep the straight line.
  Future<List<(double, double)>?> between(List<(double, double)> points) async {
    if (points.length < 2) return null;
    try {
      final answer = await ApiClient.instance.http.get(
        '/routes/driving',
        queryParameters: {
          'points': points.map((p) => '${p.$1},${p.$2}').join(';'),
        },
      );
      final data = answer.data;
      if (data is! Map || data['source'] != 'osrm') return null;
      final raw = data['points'];
      if (raw is! List || raw.length < 2) return null;
      final route = <(double, double)>[];
      for (final point in raw) {
        if (point is! List || point.length < 2) return null;
        final lat = (point[0] as num?)?.toDouble();
        final lon = (point[1] as num?)?.toDouble();
        if (lat == null || lon == null) return null;
        route.add((lat, lon));
      }
      return route;
    } catch (_) {
      return null;
    }
  }
}
