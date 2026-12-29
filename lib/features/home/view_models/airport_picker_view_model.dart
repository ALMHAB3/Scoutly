import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../models/flight_model.dart';
import '../data/home_repository.dart';

/// Finds an airport by its code, name or city.
class AirportPickerViewModel extends ViewModel {
  AirportPickerViewModel(this._known,
      {HomeRepository home = const HomeRepository()})
      : _home = home,
        _results = _known;

  static const _pause = Duration(milliseconds: 350);

  /// Shorter letters are only looked up among the known airports.
  static const _minLength = 2;

  final List<AirportOption> _known;
  final HomeRepository _home;
  Timer? _waiting;

  /// Tells the answer to the last letters from older ones.
  int _request = 0;

  List<AirportOption> get results => _results;
  List<AirportOption> _results;

  bool get isLoading => _loading;
  bool _loading = false;

  /// Filters the known airports at once, and asks the server when the typing
  /// pauses.
  void type(String query) {
    _waiting?.cancel();
    final request = ++_request;
    _results = _matches(query);
    _loading = _isLongEnough(query);
    notifyListeners();
    if (!_loading) return;
    _waiting = Timer(_pause, () async {
      final answer = await _ask(query);
      if (request != _request) return;
      _results = answer?.airports ?? _matches(query);
      _loading = false;
      notifyListeners();
    });
  }

  /// Asks the server now. Returns the airport when [query] is the code or the
  /// name of exactly one; otherwise the list shows what was found.
  Future<AirportOption?> submit(String query) async {
    if (!_isLongEnough(query)) return null;
    _waiting?.cancel();
    final request = ++_request;
    _loading = true;
    notifyListeners();
    final answer = await _ask(query);
    if (isDisposed || request != _request) return null;
    _results = answer?.airports ?? _results;
    _loading = false;
    notifyListeners();
    final isExact =
        const {'airport_code', 'airport_name'}.contains(answer?.queryType);
    return isExact && _results.length == 1 ? _results.single : null;
  }

  bool _isLongEnough(String query) => query.trim().length >= _minLength;

  List<AirportOption> _matches(String query) =>
      [..._known.where((airport) => airport.matches(query))];

  Future<AirportSearchResult?> _ask(String query) async {
    try {
      return await _home.findAirports(query);
    } catch (error) {
      debugPrint('Airport directory search failed: $error');
      return null;
    }
  }

  @override
  void dispose() {
    _waiting?.cancel();
    super.dispose();
  }
}
