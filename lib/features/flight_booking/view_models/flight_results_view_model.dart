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
    FlightAnswer? answer;
    try {
      answer = await _repository.search(_params);
    } catch (error) {
      debugPrint('Flight search failed: $error');
    }
    if (isDisposed || search != _search) return;
    _loading = false;
    _failed = answer == null;
    _partial = answer?.isPartial ?? false;
    _found = answer?.flights ?? const [];
    _show();
    if (answer != null) {
      await _repository.checkPrices(_shown, title: _priceDropTitle);
    }
  }

  /// Searches [day] instead, unless it is after the way back.
  Future<void> selectDay(DateTime day) async {
    final date = _dateOnly(day);
    if (date == _dateOnly(_params.departureDate)) return;
    final back = _params.isRoundTrip ? _params.returnDate : null;
    if (back != null && date.isAfter(_dateOnly(back))) return;
    _params = _params.onDay(date);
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
