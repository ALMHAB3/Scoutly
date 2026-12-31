import 'dart:async';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/latest_request.dart';
import '../../../core/data/landmarks_repository.dart';
import '../../../core/services/current_location_service.dart';
import '../../../core/utils/iso_day.dart';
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

  static final _search = LatestRequest();
  static final _suggestions = LatestRequest();

  /// The suggestions of the last minutes, by language, text and position.
  static final _known =
      <String, ({DateTime until, List<AttractionPlaceSuggestion> places})>{};

  static const _cityKey = 'attraction_last_city';
  static const _countryKey = 'attraction_last_country';
  static const _displayKey = 'attraction_last_display';

  /// Earlier versions also stored trip and booking destinations under the keys
  /// above; only a place the user searched for sets this one.
  static const _isSearchKey = 'attraction_last_is_search';

  /// Throws [AttractionCityNotFoundException] for a place nobody knows.
  Future<AttractionSearchPage> search(AttractionSearch search,
          {String? category, required int offset, required int limit}) =>
      _search.run((stop) async {
        bool given(String? text) => text != null && text.isNotEmpty;
        final answer = await ApiClient.instance.http.get(
          '/attractions/search',
          queryParameters: {
            'city': search.city,
            if (category != null && category != 'all') 'category': category,
            if (given(search.country)) 'country': search.country,
            if (given(search.language)) 'lang': search.language,
            if (search.latitude != null) 'lat': search.latitude,
            if (search.longitude != null) 'lon': search.longitude,
            if (search.south != null) 'bbox_south': search.south,
            if (search.west != null) 'bbox_west': search.west,
            if (search.north != null) 'bbox_north': search.north,
            if (search.east != null) 'bbox_east': search.east,
            if (given(search.placeId)) 'place_id': search.placeId,
            if (given(search.query)) 'query': search.query,
            'limit': limit,
            'offset': offset,
          },
          cancelToken: stop,
        );
        final data = answer.data;
        if (data is Map && data['city_found'] == false) {
          throw const AttractionCityNotFoundException();
        }
        return landmarkPageOf(data);
      });

  /// Places that match the typed text, the closest to the given point first.
  Future<List<AttractionPlaceSuggestion>> suggestions(String query,
      {required String language, double? latitude, double? longitude}) async {
    final text = query.trim();
    if (text.length < 2) return const [];
    final key = '$language:${_simplified(text)}:'
        '${latitude?.toStringAsFixed(2) ?? ''}:'
        '${longitude?.toStringAsFixed(2) ?? ''}';
    final known = _known[key];
    if (known != null && DateTime.now().isBefore(known.until)) {
      return known.places;
    }
    return _suggestions.run((stop) async {
      final answer = await ApiClient.instance.http.get(
        '/attractions/suggestions',
        queryParameters: {
          'query': text,
          if (language.isNotEmpty) 'lang': language,
          if (latitude != null) 'lat': latitude,
          if (longitude != null) 'lon': longitude,
        },
        cancelToken: stop,
      );
      final data = answer.data;
      if (data is! Map || data['suggestions'] is! List) return const [];
      final places = rowsOf(data, 'suggestions')
          .map(AttractionPlaceSuggestion.fromJson)
          .where((place) => place.label.isNotEmpty)
          .toList(growable: false);
      _known[key] = (
        until: DateTime.now().add(const Duration(minutes: 5)),
        places: places,
      );
      if (_known.length > 200) _known.remove(_known.keys.first);
      return places;
    });
  }

  /// Without the differences that people type interchangeably.
  static String _simplified(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064b-\u065f\u0670\u0640]'), '')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// Landmarks from all Libyan cities, mixed anew each time.
  Future<List<AttractionModel>> featured() =>
      const LandmarksRepository().featured(limit: 40);

  /// Whether the phone would tell where it is, without asking the customer.
  Future<bool> canLocate() => _location.isAllowed();

  /// Where the customer is; fails when the phone does not tell.
  Future<CurrentPlace> currentPlace() => _location.getCurrentPlace();

  /// The answers on their way are not needed any more.
  void cancel() {
    _search.cancel();
    _suggestions.cancel();
  }

  /// Counts one visit of the place for each phone and day, without a name.
  Future<void> recordVisit(String id) async {
    await ApiClient.instance.http.post(
      '/attractions/${Uri.encodeComponent(id)}/visits',
      data: {'visitor_id': await _visitorOfToday()},
    );
  }

  static Future<String> _visitorOfToday() async {
    const dateKey = 'attraction_visitor_token_date';
    const tokenKey = 'attraction_visitor_token';
    final saved = await SharedPreferences.getInstance();
    final today = isoDay(DateTime.now().toUtc());
    if (saved.getString(dateKey) == today) {
      final token = saved.getString(tokenKey);
      if (token != null && RegExp(r'^[a-f0-9]{32}$').hasMatch(token)) {
        return token;
      }
    }
    final random = Random.secure();
    final token = [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await saved.setString(dateKey, today);
    await saved.setString(tokenKey, token);
    return token;
  }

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
