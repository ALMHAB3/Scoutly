import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/location_watch.dart';
import '../../../models/attraction_model.dart';
import '../../../models/attraction_place_suggestion.dart';
import '../../../models/attraction_search_page.dart';
import '../data/attraction_search.dart';
import '../data/attractions_repository.dart';

/// The landmarks page: a search while typing, its results by category and
/// more of them while scrolling.
class AttractionsViewModel extends ViewModel {
  AttractionsViewModel(
      {AttractionsRepository places = const AttractionsRepository()})
      : _places = places;

  static const categories = [
    'all',
    'historical',
    'natural',
    'architecture',
    'landmark',
    'museum',
    'park',
    'beach',
  ];

  /// Cities offered when there is nothing to show yet.
  static const suggestedCities = [
    'Tripoli',
    'Khoms',
    'Sabratha',
    'Shahhat',
    'Benghazi',
    'Ghadames',
    'Ghat',
    'Misrata',
  ];

  static const _pageSize = 40;
  static const _suggestionPause = Duration(milliseconds: 400);
  static const _searchPause = Duration(milliseconds: 700);

  final AttractionsRepository _places;
  late final _location = LocationWatch(_places.canLocate);

  List<AttractionModel> _all = [];

  /// The landmarks of the selected category.
  List<AttractionModel> get results => _results;
  List<AttractionModel> _results = [];

  String get selectedCategory => _category;
  String _category = 'all';

  bool get isLoading => _loading;
  bool _loading = false;

  bool get isLoadingMore => _loadingMore;
  bool _loadingMore = false;

  bool get hasMore => _hasMore;
  bool _hasMore = false;

  bool get hasError => _failed;
  bool _failed = false;

  bool get cityNotFound => _notFound;
  bool _notFound = false;

  /// The customer looked for a place, or the page did for them.
  bool get hasSearched => _searched;
  bool _searched = false;

  /// The mix from all cities stands in for the city of the customer, which
  /// the phone did not tell.
  bool _standsIn = false;

  AttractionSearch _search = const AttractionSearch();
  int _offset = 0;

  /// Every new search makes the answers of the older ones worthless.
  int _searches = 0;
  int _questions = 0;
  Timer? _pause;
  String? _askedText;
  Future<List<AttractionPlaceSuggestion>>? _asked;

  /// Opens on the last landmark search, then on places near the customer,
  /// then on a mix from all cities. Trips, bookings and airports play no part.
  ///
  /// Answers with the name to write in the search field, null for none.
  Future<String?> open({required String language}) async {
    final number = _begin(searched: false);
    AttractionSearch? search;
    try {
      search = await _places.lastSearch(language: language);
    } catch (_) {
      // The page works without the last search.
    }
    var remember = true;
    if (search == null && number == _searches) {
      remember = false;
      search = await _searchHere(language);
    }
    if (number != _searches) return null;
    if (search != null) {
      final mine = _searches + 1;
      await _load(search, remember: remember);
      return mine == _searches && search.display.isNotEmpty
          ? search.display
          : null;
    }

    List<AttractionModel> featured;
    try {
      featured = await _places.featured();
    } catch (_) {
      featured = const [];
    }
    if (number != _searches) return null;
    _all = featured;
    _standsIn = true;
    _finish();
    return null;
  }

  Future<AttractionSearch?> _searchHere(String language) async {
    try {
      final here = await _location
          .locate(_places.currentPlace)
          .timeout(const Duration(seconds: 8));
      final city = here.city?.trim() ?? '';
      if (city.isEmpty) return null;
      return AttractionSearch(
          city: city, country: here.country, language: language, display: city);
    } catch (_) {
      // Places from all cities are shown instead.
      return null;
    }
  }

  /// Suggestions for the typed [text], once the customer pauses.
  Future<List<AttractionPlaceSuggestion>> suggestions(String text,
      {required String language}) {
    final query = text.trim();
    final asked = _asked;
    if (asked != null && _askedText == '$language:$query') return asked;
    return _ask(query, language, pause: _suggestionPause);
  }

  Future<List<AttractionPlaceSuggestion>> _ask(String query, String language,
      {Duration? pause}) {
    _askedText = '$language:$query';
    return _asked = _answer(query, language, pause);
  }

  Future<List<AttractionPlaceSuggestion>> _answer(
      String query, String language, Duration? pause) async {
    final number = ++_questions;
    if (query.length < 2) return const [];
    if (pause != null) await Future<void>.delayed(pause);
    if (number != _questions) return const [];
    try {
      final suggestions = await _places.suggestions(query,
          language: language,
          latitude: _search.latitude,
          longitude: _search.longitude);
      return number == _questions ? suggestions : const [];
    } catch (_) {
      return const [];
    }
  }

  /// The customer changed the text. Once they pause it is searched for, and
  /// [onSearch] tells the screen.
  void type(String text,
      {required String language, void Function()? onSearch}) {
    if (text.trim().isEmpty) return clear();
    _pause?.cancel();
    _searches++;
    if (_loading || _loadingMore) {
      _loading = false;
      _loadingMore = false;
      notifyListeners();
    }
    if (text.trim().length < 2) return;
    _pause = Timer(_searchPause, () {
      onSearch?.call();
      unawaited(submit(text, language: language));
    });
  }

  /// Searches for the typed [text], with the suggestions already asked for.
  Future<void> submit(String text, {required String language}) async {
    final query = text.trim();
    if (query.isEmpty) return;
    final asked = _askedText == '$language:$query' ? _asked : null;
    await _find(query, language, asked ?? _ask(query, language));
  }

  /// Searches for one of the [suggestedCities], in the language of the app.
  Future<void> searchCity(String name, {required String language}) =>
      _find(name, language, _ask(name, language));

  Future<void> _find(String query, String language,
      Future<List<AttractionPlaceSuggestion>> asked) async {
    _pause?.cancel();
    final number = _begin(searched: true);
    final suggestions = await asked;
    if (number != _searches) return;
    if (suggestions.isNotEmpty) {
      return choose(suggestions.first, language: language);
    }
    await _load(AttractionSearch(
        city: query, language: language, display: query, query: query));
  }

  /// Shows what is around a suggested place.
  Future<void> choose(AttractionPlaceSuggestion place,
      {required String language}) {
    _pause?.cancel();
    return _load(AttractionSearch.around(place, language: language));
  }

  /// Repeats the last search, with the category that is selected now.
  Future<void> retry() => _load(_search);

  /// Repeats the last search after a pull. Without one it shows the city of
  /// the customer if the phone tells it by now, and tells [onPlace] the name to
  /// write in the search field; otherwise it reads the mix from all cities
  /// again. What is shown stays until the answer, and also without one; false
  /// when there was none.
  Future<bool> refresh(
      {required String language, void Function(String place)? onPlace}) async {
    if (_loading) return true;
    final number = ++_searches;
    if (_loadingMore) {
      _loadingMore = false;
      notifyListeners();
    }
    try {
      if (_searched) {
        final page = await _page(_search, 0);
        if (number != _searches) return true;
        _take(page);
      } else if (await _around(language) case (final here, final page)?) {
        if (number != _searches) return true;
        _search = here;
        _searched = true;
        _take(page);
        onPlace?.call(here.display);
      } else {
        if (number != _searches) return true;
        final featured = await _places.featured();
        if (number != _searches) return true;
        _all = featured;
      }
      _notFound = false;
    } on AttractionCityNotFoundException {
      if (number != _searches) return true;
      _all = [];
      _notFound = true;
    } catch (_) {
      return number != _searches;
    }
    _failed = false;
    _finish();
    return true;
  }

  /// Shows the city of the customer once they have turned the location on, if
  /// they did not search for a place; see [refresh].
  Future<void> lookAgain(
      {required String language, void Function(String place)? onPlace}) async {
    if (_searched || !await _location.turnedOn()) return;
    await refresh(language: language, onPlace: onPlace);
  }

  /// The landmarks of the customer's city in place of the mix, if the phone
  /// tells the city. A pull does not ask for the permission.
  Future<(AttractionSearch, AttractionSearchPage)?> _around(
      String language) async {
    if (!_standsIn || !await _places.canLocate()) return null;
    final here = await _searchHere(language);
    if (here == null) return null;
    try {
      return (here, await _page(here, 0));
    } on AttractionCityNotFoundException {
      return null;
    }
  }

  Future<void> _load(AttractionSearch search, {bool remember = true}) async {
    final number = _begin(searched: true);
    _search = search;
    _offset = 0;
    _hasMore = false;
    try {
      final page = await _page(search, 0);
      if (number != _searches) return;
      _take(page);
      if (remember) _places.remember(search);
    } on AttractionCityNotFoundException {
      if (number != _searches) return;
      _all = [];
      _notFound = true;
    } catch (_) {
      if (number != _searches) return;
      _all = [];
      _failed = true;
    }
    _finish();
  }

  Future<AttractionSearchPage> _page(AttractionSearch search, int offset) =>
      _places.search(search,
          category: _category == 'all' ? null : _category,
          offset: offset,
          limit: _pageSize);

  /// Shows the first page of a search.
  void _take(AttractionSearchPage page) {
    _all = page.attractions;
    _offset = page.attractions.length;
    _hasMore = page.hasMore;
  }

  Future<void> loadMore() async {
    if (!_hasMore || _loading || _loadingMore) return;
    final number = _searches;
    _loadingMore = true;
    notifyListeners();
    try {
      final page = await _page(_search, _offset);
      if (number != _searches) return;
      final known = {for (final place in _all) place.id};
      _all = [
        ..._all,
        ...page.attractions.where((place) => known.add(place.id)),
      ];
      _offset += page.attractions.length;
      _hasMore = page.hasMore;
      _filter();
    } catch (_) {
      // Keep the visible results and allow a later scroll to retry the page.
    }
    if (number != _searches) return;
    _loadingMore = false;
    notifyListeners();
  }

  void clear() {
    _pause?.cancel();
    _searches++;
    _questions++;
    _places.cancel();
    _all = [];
    _search = const AttractionSearch();
    _offset = 0;
    _hasMore = false;
    _searched = false;
    _standsIn = false;
    _failed = false;
    _notFound = false;
    _loadingMore = false;
    _finish();
  }

  void setCategory(String category) {
    if (!categories.contains(category) || _category == category) return;
    _category = category;
    _filter();
    if (_searched) {
      unawaited(retry());
    } else {
      notifyListeners();
    }
  }

  int _begin({required bool searched}) {
    _loading = true;
    _loadingMore = false;
    _failed = false;
    _notFound = false;
    _searched = searched;
    notifyListeners();
    return ++_searches;
  }

  void _finish() {
    _filter();
    _loading = false;
    notifyListeners();
  }

  void _filter() {
    _results = [
      for (final place in _all)
        if (_category == 'all' ||
            place.category.toLowerCase() == _category ||
            // Markets have no filter of their own.
            _category == 'landmark' && place.category.toLowerCase() == 'market')
          place,
    ];
  }

  @override
  void dispose() {
    _pause?.cancel();
    _searches++;
    _questions++;
    super.dispose();
  }
}
