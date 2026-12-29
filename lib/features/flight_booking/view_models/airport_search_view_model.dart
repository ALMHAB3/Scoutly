import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../models/flight_model.dart';
import '../data/flights_repository.dart';

/// Finds an airport while its code, name or city is typed.
class AirportSearchViewModel extends ViewModel {
  AirportSearchViewModel(
      {FlightsRepository flights = const FlightsRepository()})
      : _flights = flights;

  static const _pause = Duration(milliseconds: 350);

  final FlightsRepository _flights;
  Timer? _waiting;

  /// Tells the answer to the last letters from older ones.
  int _request = 0;

  /// What was typed.
  String get query => _query;
  String _query = '';

  List<AirportOption> get airports => _airports;
  List<AirportOption> _airports = AirportOption.supported;

  bool get isLoading => _loading;
  bool _loading = true;

  /// The airports to start with.
  Future<void> load() => _ask('');

  /// Asks the server when the typing pauses.
  void type(String query) {
    _query = query;
    _request++;
    _airports = const [];
    _loading = true;
    notifyListeners();
    _waiting?.cancel();
    _waiting = Timer(_pause, () => _ask(query.trim()));
  }

  Future<void> _ask(String query) async {
    final request = ++_request;
    var found = const <AirportOption>[];
    try {
      found = await _flights.airports(query);
    } catch (error) {
      debugPrint('Airport search failed: $error');
    }
    if (request != _request) return;
    _airports = found;
    _loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _waiting?.cancel();
    super.dispose();
  }
}
