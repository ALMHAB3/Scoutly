import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/api_service.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/attraction_model.dart';
import '../../../models/attraction_place_suggestion.dart';
import '../../../models/attraction_search_page.dart';
import 'attraction_search.dart';

/// Landmarks from the server, and the last search kept on the phone. What
/// reads from the server fails without a connection.
class AttractionsRepository {
  const AttractionsRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

  static ApiService get _api => ApiService.instance;

  static const _cityKey = 'attraction_last_city';
  static const _countryKey = 'attraction_last_country';
  static const _displayKey = 'attraction_last_display';

  /// Earlier versions also stored trip and booking destinations under the keys
  /// above; only a place the user searched for sets this one.
  static const _isSearchKey = 'attraction_last_is_search';

  /// Throws [AttractionCityNotFoundException] for a place nobody knows.
  Future<AttractionSearchPage> search(AttractionSearch search,
          {String? category, required int offset, required int limit}) =>
      _api.searchAttractionPage(
        city: search.city,
        category: category,
        country: search.country,
        language: search.language,
        latitude: search.latitude,
        longitude: search.longitude,
        south: search.south,
        west: search.west,
        north: search.north,
        east: search.east,
        placeId: search.placeId,
        query: search.query,
        limit: limit,
        offset: offset,
      );

  /// Places that match the typed text, the closest to the given point first.
  Future<List<AttractionPlaceSuggestion>> suggestions(String query,
          {required String language, double? latitude, double? longitude}) =>
      _api.searchAttractionSuggestions(query,
          language: language, latitude: latitude, longitude: longitude);

  /// Landmarks from all Libyan cities, mixed anew each time.
  Future<List<AttractionModel>> featured() =>
      _api.featuredAttractions(limit: 40);

  /// Where the customer is; fails when the phone does not tell.
  Future<CurrentPlace> currentPlace() => _location.getCurrentPlace();

  /// The answers on their way are not needed any more.
  void cancel() => _api.cancelAttractionRequests();

  Future<void> recordVisit(String id) => _api.recordAttractionVisit(id);

  /// The place the customer searched for last time, if any.
  Future<AttractionSearch?> lastSearch({required String language}) async {
    final saved = await SharedPreferences.getInstance();
    if (saved.getBool(_isSearchKey) != true) return null;
    final city = saved.getString(_cityKey) ?? '';
    final country = saved.getString(_countryKey) ?? '';
    if (city.trim().isEmpty && country.trim().isEmpty) return null;
    final display = saved.getString(_displayKey)?.trim() ?? '';
    return AttractionSearch(
      city: city,
      country: country,
      language: language,
      display: display.isEmpty ? city.trim() : display,
    );
  }

  void remember(AttractionSearch search) {
    final country = search.country?.trim() ?? '';
    if (search.city.trim().isEmpty && country.isEmpty) return;
    unawaited(() async {
      try {
        final saved = await SharedPreferences.getInstance();
        await saved.setString(_cityKey, search.city.trim());
        await saved.setString(_countryKey, country);
        await saved.setString(_displayKey, search.display.trim());
        await saved.setBool(_isSearchKey, true);
      } catch (_) {
        // Only the next opening starts without the last search.
      }
    }());
  }
}
