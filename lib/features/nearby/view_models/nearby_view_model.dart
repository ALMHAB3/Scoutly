import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/favorite_place.dart';
import '../../../models/map_search_result.dart';
import '../../favorites/data/favorites_store.dart';
import '../data/nearby_repository.dart';

/// The categories of places; their names are the server's.
enum NearbyFilter { all, landmark, restaurant, cafe, attraction }

/// Restaurants, cafés and landmarks around the customer.
class NearbyViewModel extends ViewModel {
  NearbyViewModel({NearbyRepository nearby = const NearbyRepository()})
      : _nearby = nearby {
    follow(_favorites);
  }

  static const _patience = Duration(seconds: 18);

  static FavoritesStore get _favorites => FavoritesStore.instance;

  final NearbyRepository _nearby;
  String? _language;
  Position? _position;
  String _query = '';
  int _readings = 0;

  /// Everything around the customer, for the map.
  List<MapSearchResult> get allPlaces => _all;
  List<MapSearchResult> _all = const [];

  /// What the filter and the search leave.
  List<MapSearchResult> get places => _places;
  List<MapSearchResult> _places = const [];

  NearbyFilter get filter => _filter;
  NearbyFilter _filter = NearbyFilter.all;

  bool get isLoading => _loading;
  bool _loading = false;

  /// Why the position is not known.
  CurrentLocationError? get locationError => _locationError;
  CurrentLocationError? _locationError;

  /// Some or all places could not be read.
  bool get placesFailed => _placesFailed;
  bool _placesFailed = false;

  /// Reads the places, and reads them again when the language changes.
  void useLanguage(String language) {
    final next = language.toLowerCase().startsWith('ar') ? 'ar' : 'en';
    if (next == _language) return;
    final first = _language == null;
    _language = next;
    unawaited(first ? reload() : _readPlaces());
  }

  Future<void> reload() async {
    _loading = true;
    _locationError = null;
    _position = null;
    notifyListeners();
    try {
      _position = await _nearby.position();
    } on CurrentLocationException catch (error) {
      _locationError = error.reason;
    }
    await _readPlaces();
  }

  Future<void> _readPlaces() async {
    final reading = ++_readings;
    final position = _position;
    _placesFailed = false;
    if (position == null) return _show(const []);
    _loading = true;
    notifyListeners();
    try {
      final answers = await Future.wait([
        for (final category in const [
          'restaurant',
          'cafe',
          'attraction',
          'landmark',
        ])
          _nearby.places(
            category,
            latitude: position.latitude,
            longitude: position.longitude,
            language: _language ?? 'ar',
          ),
      ]).timeout(_patience);
      if (reading != _readings) return;
      _placesFailed = answers.any((answer) => answer.isFailure);
      _show([
        for (final answer in answers)
          for (final place in answer.data ?? const <MapSearchResult>[])
            if (place.latitude != null && place.longitude != null) place,
      ]);
    } catch (_) {
      if (reading != _readings) return;
      _placesFailed = true;
      _show(const []);
    }
  }

  void _show(List<MapSearchResult> places) {
    _all = List.unmodifiable(places);
    _loading = false;
    _select();
  }

  void setFilter(NearbyFilter filter) {
    _filter = filter;
    _select();
  }

  void search(String query) {
    _query = query.toLowerCase();
    _select();
  }

  void _select() {
    _places = [
      for (final place in _all)
        if ((_filter == NearbyFilter.all || place.category == _filter.name) &&
            (place.title.toLowerCase().contains(_query) ||
                place.address.toLowerCase().contains(_query)))
          place,
    ];
    notifyListeners();
  }

  bool isSaved(MapSearchResult place) =>
      _favorites.isFavorite(FavoritePlace.fromMapSearchResult(place).id);

  void toggleSaved(MapSearchResult place) =>
      unawaited(_favorites.toggle(FavoritePlace.fromMapSearchResult(place)));
}
