import 'package:geolocator/geolocator.dart';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/attraction_map_viewport.dart';
import '../../../models/map_search_result.dart';

/// Places around the customer and landmarks on the map.
class NearbyRepository {
  const NearbyRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

  static ApiService get _api => ApiService.instance;

  /// What the map service is asked for in each category.
  static const _queries = {
    'restaurant': 'restaurants',
    'cafe': 'cafes',
    'attraction': 'tourist attractions',
    'landmark': 'landmarks',
  };

  /// Throws a [CurrentLocationException] when the phone does not tell.
  Future<Position> position() => _location.getPosition();

  Future<ApiResult<List<MapSearchResult>>> places(
    String category, {
    required double latitude,
    required double longitude,
    required String language,
  }) =>
      _api.searchGoogleMaps(
        query: _queries[category]!,
        latitude: latitude,
        longitude: longitude,
        category: category,
        language: language,
      );

  /// Fails without a connection, or when a newer area was asked for.
  Future<AttractionMapViewport> landmarksIn(MapArea area,
          {required String language}) =>
      _api.searchAttractionMap(
        south: area.south,
        west: area.west,
        north: area.north,
        east: area.east,
        zoom: area.zoom,
        language: language,
      );

  /// The answer on its way is not needed any more.
  void cancelLandmarks() => _api.cancelAttractionMapRequest();
}
