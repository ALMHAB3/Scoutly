import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../models/hotel_destination_suggestion.dart';
import '../data/hotels_repository.dart';

/// Places offered while the customer types where the hotel should be: the
/// cities of Libya at once, and then what else the server knows.
class HotelDestinationsViewModel extends ViewModel {
  HotelDestinationsViewModel(
      {HotelsRepository hotels = const HotelsRepository()})
      : _hotels = hotels;

  /// The server is not asked about a single letter.
  static const _shortestQuery = 2;
  static const _typingPause = Duration(milliseconds: 350);

  final HotelsRepository _hotels;

  List<HotelDestinationSuggestion> get suggestions => _suggestions;
  List<HotelDestinationSuggestion> _suggestions = const [];

  bool get isLoading => _loading;
  bool _loading = false;

  bool get hasFailed => _failed;
  bool _failed = false;

  String _query = '';
  Timer? _pause;

  /// Completes when the answer on its way is not needed any more.
  Completer<void>? _request;

  /// Asks for places once the customer stops typing.
  void type(String text, {required String language}) {
    if (!_start(text)) return;
    _pause = Timer(_typingPause, () => _load(language));
  }

  /// Asks for places at once, unless they are already there.
  Future<void> ask(String text, {required String language}) async {
    if (_suggestions.isNotEmpty && _query == text.trim() && !_loading) return;
    if (_start(text)) await _load(language);
  }

  /// A place was chosen.
  void clear() => _start('');

  /// False when [text] is too short to ask the server about.
  bool _start(String text) {
    _giveUp();
    _query = text.trim();
    _suggestions = HotelDestinationSuggestion.citiesMatching(_query);
    _failed = false;
    _loading = _query.length >= _shortestQuery;
    notifyListeners();
    return _loading;
  }

  Future<void> _load(String language) async {
    final request = _request = Completer<void>();
    var found = const <HotelDestinationSuggestion>[];
    var failed = false;
    try {
      found = await _hotels.destinations(
        _query,
        language: language.toLowerCase().startsWith('ar') ? 'ar' : 'en',
        unneeded: request.future,
      );
    } catch (_) {
      failed = true;
    }
    if (request.isCompleted) return;
    final known = {for (final place in _suggestions) place.name};
    _suggestions = [
      ..._suggestions,
      ...found.where((place) => known.add(place.name)),
    ];
    _failed = failed && _suggestions.isEmpty;
    _loading = false;
    notifyListeners();
  }

  void _giveUp() {
    _pause?.cancel();
    final request = _request;
    if (_loading && request != null && !request.isCompleted) {
      request.complete();
    }
    _request = null;
  }

  @override
  void dispose() {
    _giveUp();
    super.dispose();
  }
}
