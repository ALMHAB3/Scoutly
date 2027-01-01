import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/price_comparison.dart';
import '../../../models/flight_model.dart';
import '../../../models/flight_price_breakdown.dart';
import '../../../models/flight_search.dart';
import '../data/flights_repository.dart';

/// The flights found by a search, sorted.
class FlightResultsViewModel extends ViewModel {
  FlightResultsViewModel(
    this._params, {
    FlightsRepository flights = const FlightsRepository(),
    PriceComparison? comparison,
  })  : _repository = flights,
        _comparison = comparison ?? PriceComparison.forProfile() {
    _comparison.addListener(_show);
  }

  final FlightsRepository _repository;

  /// Compares prices in the currency of the customer.
  final PriceComparison _comparison;

  FlightSearchParams get params => _params;
  FlightSearchParams _params;

  List<FlightModel> get flights => _shown;
  List<FlightModel> _shown = const [];
  List<FlightModel> _found = const [];

  bool get isLoading => _loading;
  bool _loading = false;

  bool get hasFailed => _failed;
  bool _failed = false;

  /// Whether some of the providers are silent.
  bool get isPartial => _partial;
  bool _partial = false;

  FlightSort get sort => _sort;
  FlightSort _sort = FlightSort.cheapest;

  /// The title of the message about watched flights that got cheaper.
  String _priceDropTitle = '';
  int _search = 0;

  /// How many airlines fly.
  int get airlines => {
        for (final flight in _shown)
          if (flight.airline.trim() case final airline when airline.isNotEmpty)
            airline.toLowerCase(),
      }.length;

  /// Whether there is a seat for each traveler.
  bool isAvailable(FlightModel flight) =>
      flight.seatsAvailable >= _params.passengers;

  /// In the currency of the flight, with taxes and fees.
  double pricePerPerson(FlightModel flight) {
    final travelers = _params.passengers < 1 ? 1 : _params.passengers;
    return _total(flight, travelers) / travelers;
  }

  Future<void> load({required String priceDropTitle}) {
    _priceDropTitle = priceDropTitle;
    return retry();
  }

  Future<void> retry() async {
    final search = ++_search;
    _loading = true;
    _failed = _partial = false;
    _found = const [];
    _show();
    _comparison.refresh();
    final answer = await _ask();
    if (isDisposed || search != _search) return;
    _loading = false;
    if (answer != null) return _take(answer);
    _failed = true;
    _show();
  }

  /// Searches again after a pull. The present flights stay until the answer,
  /// and also without one; false when there was none.
  Future<bool> refresh() async {
    if (_loading) return true;
    final search = ++_search;
    _comparison.refresh();
    final answer = await _ask();
    if (isDisposed || search != _search) return true;
    if (answer == null) return false;
    await _take(answer);
    return true;
  }

  /// Null without an answer.
  Future<FlightAnswer?> _ask() async {
    try {
      return await _repository.search(_params);
    } catch (error) {
      debugPrint('Flight search failed: $error');
      return null;
    }
  }

  Future<void> _take(FlightAnswer answer) {
    _failed = false;
    _partial = answer.isPartial;
    _found = answer.flights;
    _show();
    return _repository.checkPrices(_shown, title: _priceDropTitle);
  }

  /// Searches [day] instead. A way back before it moves along.
  Future<void> selectDay(DateTime day) async {
    if (_dateOnly(day) == _dateOnly(_params.departureDate)) return;
    _params = _params.onDay(day);
    await retry();
  }

  /// Comes back on [day] instead.
  Future<void> selectReturn(DateTime day) async {
    final back = _params.returnDate;
    if (back != null && _dateOnly(day) == _dateOnly(back)) return;
    _params = _params.backOn(day);
    await retry();
  }

  void setSort(FlightSort sort) {
    _sort = sort;
    _show();
  }

  void _show() {
    _shown = [..._found]..sort(switch (_sort) {
        FlightSort.fastest => (a, b) =>
            a.durationMinutes.compareTo(b.durationMinutes),
        FlightSort.cheapest => (a, b) {
            final order = _comparison.compare(_comparable(a), _comparable(b));
            return order != 0 ? order : a.id.compareTo(b.id);
          },
      });
    notifyListeners();
  }

  /// The price to compare, in the currency of the customer. Null for a round
  /// trip, because the prices have no way back in them.
  double? _comparable(FlightModel flight) {
    if (_params.isRoundTrip ||
        flight.comparisonTotal(
                passengers: _params.passengers, seatClass: _params.seatClass) ==
            null) {
      return null;
    }
    return _comparison.convert(
        _total(flight, _params.passengers), flight.priceCurrencyCode);
  }

  double _total(FlightModel flight, int travelers) =>
      FlightPriceBreakdown.forSearch(
        flight: flight,
        passengers: travelers,
        seatClass: _params.seatClass,
      ).total;

  static DateTime _dateOnly(DateTime time) =>
      DateTime(time.year, time.month, time.day);

  @override
  void dispose() {
    _comparison
      ..removeListener(_show)
      ..dispose();
    super.dispose();
  }
}
