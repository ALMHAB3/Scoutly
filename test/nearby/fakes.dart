import 'package:geolocator/geolocator.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/nearby/data/nearby_repository.dart';
import 'package:scoutly/models/attraction_map_viewport.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:scoutly/models/map_search_result.dart';

MapSearchResult place(
  String title, {
  String category = 'restaurant',
  double? latitude = 32.1,
  double? longitude = 20.2,
}) =>
    MapSearchResult(
      title: title,
      address: '$title street',
      category: category,
      placeId: title,
      latitude: latitude,
      longitude: longitude,
    );

AttractionModel landmarkAt(String id, double latitude, double longitude) =>
    AttractionModel.fromJson({
      'id': id,
      'name': id,
      'city': 'Benghazi',
      'country': 'Libya',
      'category': 'historical',
      'latitude': latitude,
      'longitude': longitude,
    });

Position positionAt(double latitude, double longitude) => Position(
      latitude: latitude,
      longitude: longitude,
      timestamp: DateTime(2027),
      accuracy: 1,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

class FakeNearbyRepository implements NearbyRepository {
  final calls = <String>[];

  /// Null means the phone does not tell where it is.
  Position? here = positionAt(32.1, 20.2);
  Future<ApiResult<List<MapSearchResult>>> Function(String category) onPlaces =
      (category) async =>
          ApiResult.success([place('$category 1', category: category)]);
  Future<AttractionMapViewport> Function(MapArea area) onLandmarks =
      (_) async => const AttractionMapViewport(attractions: []);

  @override
  Future<bool> canLocate() async => here != null;

  @override
  Future<Position> position() async {
    calls.add('position');
    return here ??
        (throw const CurrentLocationException(
            CurrentLocationError.permissionDenied));
  }

  @override
  Future<ApiResult<List<MapSearchResult>>> places(String category,
      {required double latitude,
      required double longitude,
      required String language}) {
    calls.add('$category $latitude,$longitude $language');
    return onPlaces(category);
  }

  @override
  Future<AttractionMapViewport> landmarksIn(MapArea area,
      {required String language}) {
    calls.add('landmarks ${area.south} $language');
    return onLandmarks(area);
  }

  @override
  void cancelLandmarks() => calls.add('cancel');
}
