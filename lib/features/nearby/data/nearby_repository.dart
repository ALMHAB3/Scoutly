import 'package:geolocator/geolocator.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/latest_request.dart';
import '../../../core/services/api_result.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/attraction_map_viewport.dart';
import '../../../models/map_search_result.dart';

/// Places around the customer and landmarks on the map.
class NearbyRepository {
  const NearbyRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

  static final _landmarks = LatestRequest();

  /// What the map service is asked for in each category.
  static const _queries = {
    'restaurant': 'restaurants',
    'cafe': 'cafes',
    'attraction': 'tourist attractions',
    'landmark': 'landmarks',
  };

  /// Whether the phone would tell where it is, without asking the customer.
  Future<bool> canLocate() => _location.isAllowed();

  /// Throws a [CurrentLocationException] when the phone does not tell.
  Future<Position> position() => _location.getPosition();

  Future<ApiResult<List<MapSearchResult>>> places(
    String category, {
    required double latitude,
    required double longitude,
    required String language,
  }) =>
      ApiClient.instance.list(
        '/maps/search',
        'results',
        MapSearchResult.fromJson,
        query: {
          'query': _queries[category]!,
          'lat': latitude,
          'lng': longitude,
          'category': category,
          'language': language.toLowerCase().startsWith('ar') ? 'ar' : 'en',
          'limit': 10,
        },
      );

  /// Fails without a connection, or when a newer area was asked for.
  Future<AttractionMapViewport> landmarksIn(MapArea area,
          {required String language}) =>
      _landmarks.run((stop) async {
        final answer = await ApiClient.instance.http.get(
          '/attractions/map',
          queryParameters: {
            'south': area.south,
            'west': area.west,
            'north': area.north,
            'east': area.east,
            'zoom': area.zoom.round(),
            'min_rate': 0,
            if (language.isNotEmpty) 'lang': language,
          },
          cancelToken: stop,
        );
        final data = answer.data;
        if (data is! Map || data['attractions'] is! List) {
          throw const FormatException('Unexpected landmark map answer');
        }
        return AttractionMapViewport.fromJson(Map<String, dynamic>.from(data));
      });

  /// The answer on its way is not needed any more.
  void cancelLandmarks() => _landmarks.cancel();
}
