import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../../../core/constants/libya_scope.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/current_location_service.dart';
import '../../../core/services/location_watch.dart';
import '../../../models/attraction_map_viewport.dart';
import '../../../models/attraction_model.dart';
import '../../../models/favorite_place.dart';
import '../../../models/map_search_result.dart';
import '../../favorites/data/favorites_store.dart';
import '../data/nearby_repository.dart';

enum MapLayer { favorites, restaurants, cafes, attractions }

/// A marker on the map: a place, a saved place or a group of landmarks.
class MapPlace {
  const MapPlace({
    required this.title,
    required this.subtitle,
    required this.point,
    required this.layer,
    this.result,
    this.savedId,
    this.clusterCount,
  });

  final String title;
  final String subtitle;
  final LatLng point;
  final MapLayer layer;

  /// What the search knows about the place.
  final MapSearchResult? result;

  /// The name the place has among the saved ones.
  final String? savedId;

  /// How many landmarks the marker stands for, when seen from far away.
  final int? clusterCount;
}

/// The map of places in layers, with the landmarks of the visible area.
class PlacesMapViewModel extends ViewModel {
  PlacesMapViewModel({
    this.selectedPlace,
    List<MapSearchResult> places = const [],
    NearbyRepository nearby = const NearbyRepository(),
  })  : _given = places,
        _nearby = nearby,
        _zoom = selectedPlace == null ? 12 : 16 {
    _loading = _needsPosition;
    follow(_favorites);
  }

  static const _rest = Duration(milliseconds: 500);
  static const _fresh = Duration(minutes: 5);
  static const _groupedBelow = 7;

  static FavoritesStore get _favorites => FavoritesStore.instance;

  final MapSearchResult? selectedPlace;
  final List<MapSearchResult> _given;
  final NearbyRepository _nearby;
  late final _location = LocationWatch(_nearby.canLocate);

  bool get _needsPosition => selectedPlace == null && _given.isEmpty;

  bool get isLoading => _loading;
  bool _loading = false;

  MapLayer? get layer => _layer;
  MapLayer? _layer;

  LatLng? get myLocation => _myLocation;
  LatLng? _myLocation;

  CurrentLocationError? get locationError => _locationError;
  CurrentLocationError? _locationError;

  /// The landmarks of the visible area could not be read.
  bool get landmarksFailed => _landmarksFailed;
  bool _landmarksFailed = false;

  var _landmarks = const AttractionMapViewport(attractions: []);
  final _known =
      <String, ({DateTime until, AttractionMapViewport landmarks})>{};
  double _zoom;
  Timer? _resting;
  int _areas = 0;

  /// Where the map opens, whatever layer is shown later. Null when no place
  /// has a position.
  LatLng? get center {
    final selected = selectedPlace;
    if (selected?.latitude != null && selected?.longitude != null) {
      return LatLng(selected!.latitude!, selected.longitude!);
    }
    return _myLocation ?? _placesIn(null).firstOrNull?.point;
  }

  /// Finds the customer, unless the map was opened for certain places.
  Future<void> locate() async {
    if (!_needsPosition) return;
    _loading = true;
    notifyListeners();
    await _locate();
    _loading = false;
    notifyListeners();
  }

  /// Finds the customer once they have turned the location on. True when the
  /// map is to go there.
  Future<bool> lookAgain() async {
    if (_loading || !await _location.turnedOn()) return false;
    await _locate();
    notifyListeners();
    return _locationError == null;
  }

  Future<void> _locate() async {
    try {
      final position = await _location.locate(_nearby.position);
      final here = LatLng(position.latitude, position.longitude);
      // Places are Libya-only; start in Tripoli when the customer is abroad.
      _myLocation = LibyaScope.contains(here) ? here : LibyaScope.defaultCenter;
      _locationError = null;
    } on CurrentLocationException catch (error) {
      _locationError = error.reason;
      _myLocation = LibyaScope.defaultCenter;
    }
  }

  /// Null shows every layer.
  void showLayer(MapLayer? layer) {
    _layer = layer;
    notifyListeners();
  }

  /// The customer moves the map; its landmarks are read once it rests.
  void moved(MapArea area, {required String language}) {
    _zoom = area.zoom;
    _resting?.cancel();
    _resting = Timer(_rest, () => unawaited(show(area, language: language)));
  }

  /// The map zoomed without the customer dragging it.
  void zoomed(double zoom) => _zoom = zoom;

  /// Reads the landmarks of the visible [area].
  Future<void> show(MapArea area, {required String language}) async {
    final number = ++_areas;
    final key = [
      for (final edge in [area.south, area.west, area.north, area.east])
        edge.toStringAsFixed(3),
      area.zoom.round(),
      language,
    ].join(':');
    final known = _known[key];
    if (known != null && DateTime.now().isBefore(known.until)) {
      _nearby.cancelLandmarks();
      return _shown(area, known.landmarks);
    }
    try {
      final landmarks = await _nearby.landmarksIn(area, language: language);
      if (number != _areas) return;
      _known[key] = (until: DateTime.now().add(_fresh), landmarks: landmarks);
      if (_known.length > 32) _known.remove(_known.keys.first);
      _shown(area, landmarks);
    } catch (_) {
      // Leaving an area cancels its request; that is no failure.
      if (number != _areas) return;
      _landmarks = const AttractionMapViewport(attractions: []);
      _landmarksFailed = true;
      notifyListeners();
    }
  }

  void _shown(MapArea area, AttractionMapViewport landmarks) {
    _landmarks = landmarks;
    _landmarksFailed = false;
    _zoom = area.zoom;
    notifyListeners();
  }

  /// The markers of the shown layer.
  List<MapPlace> get visible => _placesIn(_layer);

  List<MapPlace> _placesIn(MapLayer? shown) {
    final list = <MapPlace>[];
    final ids = <String?>{};
    for (final result in _given) {
      if (result.latitude == null || result.longitude == null) continue;
      final layer = _layerOf(result.category);
      if (layer == null || shown != null && shown != layer) continue;
      final place = markerOf(result);
      list.add(place);
      ids.add(place.savedId);
    }
    if (shown == null || shown == MapLayer.attractions) {
      final grouped = <String>{};
      if (_zoom < _groupedBelow) {
        for (final cluster in _landmarks.clusters) {
          grouped.addAll(cluster.places.map((place) => place.id));
          list.add(MapPlace(
            title: '',
            subtitle: '',
            point: LatLng(cluster.latitude, cluster.longitude),
            layer: MapLayer.attractions,
            clusterCount: cluster.count,
          ));
        }
      }
      for (final landmark in _landmarks.attractions) {
        if (grouped.contains(landmark.id) ||
            landmark.latitude.abs() > 90 ||
            landmark.longitude.abs() > 180) {
          continue;
        }
        final place = markerOf(_resultOf(landmark));
        if (ids.add(place.savedId)) list.add(place);
      }
    }
    if (shown == null || shown == MapLayer.favorites) {
      for (final saved in _favorites.all) {
        if (saved.latitude == null ||
            saved.longitude == null ||
            ids.contains(saved.id)) {
          continue;
        }
        list.add(MapPlace(
          title: saved.title,
          subtitle: saved.subtitle,
          point: LatLng(saved.latitude!, saved.longitude!),
          layer: MapLayer.favorites,
          savedId: saved.id,
        ));
      }
    }
    return list;
  }

  /// A place of the search, which must have a position, as a marker.
  MapPlace markerOf(MapSearchResult result) => MapPlace(
        title: result.title,
        subtitle: result.address,
        point: LatLng(result.latitude!, result.longitude!),
        layer: _layerOf(result.category) ?? MapLayer.attractions,
        result: result,
        savedId: FavoritePlace.fromMapSearchResult(result).id,
      );

  static MapLayer? _layerOf(String category) => switch (category) {
        'restaurant' => MapLayer.restaurants,
        'cafe' => MapLayer.cafes,
        'landmark' || 'attraction' => MapLayer.attractions,
        _ => null,
      };

  static MapSearchResult _resultOf(AttractionModel landmark) => MapSearchResult(
        title: landmark.name,
        address: [landmark.city, landmark.country]
            .where((part) => part.trim().isNotEmpty)
            .join(', '),
        category: 'attraction',
        placeId: landmark.id,
        rating: landmark.rating,
        reviews: landmark.reviewCount,
        latitude: landmark.latitude,
        longitude: landmark.longitude,
        type: landmark.category,
        thumbnail: landmark.imageUrl,
      );

  bool isSaved(MapPlace place) =>
      place.savedId != null && _favorites.isFavorite(place.savedId!);

  void toggleSaved(MapPlace place) {
    final result = place.result;
    if (result != null) {
      unawaited(_favorites.toggle(FavoritePlace.fromMapSearchResult(result)));
    } else if (place.savedId != null) {
      unawaited(_favorites.remove(place.savedId!));
    }
  }

  @override
  void dispose() {
    _resting?.cancel();
    _areas++;
    _nearby.cancelLandmarks();
    super.dispose();
  }
}
