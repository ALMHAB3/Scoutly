import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../models/flight_model.dart';
import '../../flight_booking/logic/flexible_flight_selection.dart';
import '../../flight_booking/logic/flight_controller.dart';
import '../data/home_repository.dart';

/// The flight search on the home page.
///
/// Travelers and class are chosen after the flight, so the search asks for
/// one adult in economy.
class FlightCardViewModel extends ViewModel {
  FlightCardViewModel({
    HomeRepository home = const HomeRepository(),
    DateTime Function() clock = DateTime.now,
  })  : _home = home,
        _clock = clock,
        _departureDate = clock().add(const Duration(days: 7)),
        _returnDate = clock().add(const Duration(days: 14));

  final HomeRepository _home;
  final DateTime Function() _clock;

  /// The airports to choose from.
  List<AirportOption> get airports => _airports;
  List<AirportOption> _airports = AirportOption.supported;

  AirportOption get origin => _origin;
  AirportOption _origin = AirportOption.byCode('MRA')!;
  bool _originEdited = false;
  set origin(AirportOption airport) {
    _originEdited = true;
    _origin = airport;
    _keep(airport);
  }

  AirportOption get destination => _destination;
  AirportOption _destination = AirportOption.byCode('MJI')!;
  bool _destinationEdited = false;
  set destination(AirportOption airport) {
    _destinationEdited = true;
    _destination = airport;
    _keep(airport);
  }

  /// The cities as the server names them.
  String get originCity => _cityOf(_origin);
  String get destinationCity => _cityOf(_destination);

  bool get isRoundTrip => _roundTrip;
  bool _roundTrip = true;
  set isRoundTrip(bool value) {
    _roundTrip = value;
    if (_flexible case final flexible? when value) _returnAfter(flexible);
    notifyListeners();
  }

  DateTime get departureDate => _departureDate;
  DateTime _departureDate;

  /// Choosing a day ends the flexible dates.
  set departureDate(DateTime day) {
    _flexible = null;
    _departureDate = day;
    if (_returnDate.isBefore(day)) {
      _returnDate = day.add(const Duration(days: 7));
    }
    notifyListeners();
  }

  /// Not part of the search one way, but kept for the way back.
  DateTime get returnDate => _returnDate;
  DateTime _returnDate;
  set returnDate(DateTime day) {
    _flexible = null;
    _returnDate = day;
    notifyListeners();
  }

  /// Months and a length instead of days.
  FlexibleFlightSelection? get flexible => _flexible;
  FlexibleFlightSelection? _flexible;
  set flexible(FlexibleFlightSelection? selection) {
    _flexible = selection;
    if (selection != null) {
      final first =
          selection.departureMonths.reduce((a, b) => a.isBefore(b) ? a : b);
      final now = _clock();
      final isThisMonth = first.year == now.year && first.month == now.month;
      _departureDate =
          isThisMonth ? DateTime(now.year, now.month, now.day) : first;
      if (_roundTrip) _returnAfter(selection);
    }
    notifyListeners();
  }

  bool get isSearching => _searching;
  bool _searching = false;

  /// Takes the server's airports; the built-in ones serve without them.
  Future<void> loadAirports() async {
    try {
      final found = (await _home.findAirports('')).airports;
      if (found.isEmpty) return;
      _airports = found;
      notifyListeners();
    } catch (error) {
      debugPrint(
          'Airport directory unavailable; using built-in airports: $error');
    }
  }

  /// Proposes the airport closest to the phone as the origin. This runs on
  /// its own when the page opens: without the location the default stays.
  Future<void> startFromHere() async {
    final airport = await _home.nearestAirport();
    if (airport == null || _originEdited) return;
    if (airport.code == _destination.code) {
      // A destination the customer chose is theirs; only the default moves.
      if (_destinationEdited) return;
      _destination = AirportOption.byCode('BEN')!;
    }
    _origin = airport;
    notifyListeners();
  }

  void swap() {
    _originEdited = true;
    final origin = _origin;
    _origin = _destination;
    _destination = origin;
    notifyListeners();
  }

  /// Hands the search to [open], which shows the results; false when both
  /// airports are the same.
  Future<bool> search(Future<void> Function(FlightSearchParams) open) async {
    if (_origin.code == _destination.code) return false;
    final flexible = _flexible;
    _searching = true;
    notifyListeners();
    try {
      await open(FlightSearchParams(
        originCode: _origin.code,
        originCity: originCity,
        destinationCode: _destination.code,
        destinationCity: destinationCity,
        departureDate: _departureDate,
        returnDate: _roundTrip ? _returnDate : null,
        isRoundTrip: _roundTrip,
        flexibleDepartureMonths: flexible?.departureMonths ?? const [],
        flexibleTripDurationDays: flexible?.tripDurationDays ?? 7,
        flexibleWeekendsOnly: flexible?.weekendsOnly ?? false,
      ));
    } finally {
      _searching = false;
      notifyListeners();
    }
    return true;
  }

  void _returnAfter(FlexibleFlightSelection selection) => _returnDate =
      _departureDate.add(Duration(days: selection.tripDurationDays));

  void _keep(AirportOption chosen) {
    _airports = [
      ..._airports.where((airport) => airport.code != chosen.code),
      chosen,
    ];
    notifyListeners();
  }

  String _cityOf(AirportOption chosen) {
    final listed =
        _airports.where((airport) => airport.code == chosen.code).firstOrNull;
    return (listed ?? AirportOption.byCode(chosen.code) ?? chosen).city;
  }
}
