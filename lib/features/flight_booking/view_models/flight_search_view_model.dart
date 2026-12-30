import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../models/flexible_flight_selection.dart';
import '../../../models/flight_model.dart';
import '../../../models/flight_search.dart';
import '../data/flights_repository.dart';

/// An airport, and its city when the search came with a name for it.
typedef FlightPlace = ({String code, String? city});

/// The form that searches flights.
class FlightSearchViewModel extends ViewModel {
  FlightSearchViewModel({
    FlightSearchRouteArgs start = const FlightSearchRouteArgs(),
    FlightsRepository flights = const FlightsRepository(),
    DateTime Function() clock = DateTime.now,
  })  : _flights = flights,
        _clock = clock,
        _passengers = start.passengers ?? 1,
        _seatClass = start.seatClass ?? 'economy',
        _originGiven = start.originCode != null || start.originCity != null,
        _origin = _place(start.originCode, start.originCity, usual: 'MRA'),
        _destination =
            _place(start.destinationCode, start.destinationCity, usual: 'MJI'),
        _departure = start.departureDate ?? clock().add(_week),
        _return = start.returnDate,
        _roundTrip = start.roundTrip;

  static const _week = Duration(days: 7);

  static FlightPlace _place(String? code, String? city,
      {required String usual}) {
    if (code != null) return (code: code, city: city);
    final airport = city == null ? null : AirportOption.byCity(city);
    return airport == null
        ? (code: usual, city: null)
        : (code: airport.code, city: city);
  }

  final FlightsRepository _flights;
  final DateTime Function() _clock;
  final int _passengers;
  final String _seatClass;

  FlightPlace get origin => _origin;
  FlightPlace _origin;

  /// Whether the origin was given or chosen; otherwise the phone tells it.
  bool _originGiven;

  FlightPlace get destination => _destination;
  FlightPlace _destination;

  /// Whether the airport next to the phone is being looked up.
  bool get isLocating => _locating;
  bool _locating = false;

  bool get isRoundTrip => _roundTrip;
  bool _roundTrip;

  DateTime get departure => _departure;
  DateTime _departure;

  /// Null one way.
  DateTime? get returnDate => _roundTrip ? _return : null;
  DateTime? _return;

  /// Months and a length instead of days.
  FlexibleFlightSelection? get flexible => _flexible;
  FlexibleFlightSelection? _flexible;

  /// Leaves from the airport next to the phone, unless another one was given
  /// or is chosen in the meantime.
  Future<void> startFromHere() async {
    if (_originGiven) return;
    _locating = true;
    notifyListeners();
    final airport = await _flights.nearestAirport();
    _locating = false;
    if (airport != null && !_originGiven) {
      _origin = (code: airport.code, city: null);
    }
    notifyListeners();
  }

  void chooseOrigin(AirportOption airport) {
    _originGiven = true;
    _origin = (code: airport.code, city: null);
    notifyListeners();
  }

  void chooseDestination(AirportOption airport) {
    _destination = (code: airport.code, city: null);
    notifyListeners();
  }

  void swap() {
    _originGiven = true;
    final origin = _origin;
    _origin = _destination;
    _destination = origin;
    notifyListeners();
  }

  void setRoundTrip(bool value) {
    _roundTrip = value;
    if (value) {
      if (_flexible case final flexible?) {
        _return = _after(flexible);
      } else {
        _return ??= _departure.add(_week);
      }
    }
    notifyListeners();
  }

  /// Choosing a day ends the flexible dates.
  void setDeparture(DateTime day) {
    _flexible = null;
    _departure = day;
    if (_return?.isBefore(day) ?? false) _return = day.add(_week);
    notifyListeners();
  }

  void setReturn(DateTime day) {
    _flexible = null;
    _return = day;
    notifyListeners();
  }

  void setFlexible(FlexibleFlightSelection selection) {
    final first =
        selection.departureMonths.reduce((a, b) => a.isBefore(b) ? a : b);
    final now = _clock();
    final isThisMonth = first.year == now.year && first.month == now.month;
    _flexible = selection;
    _departure = isThisMonth ? DateTime(now.year, now.month, now.day) : first;
    _return = _after(selection);
    notifyListeners();
  }

  DateTime _after(FlexibleFlightSelection selection) =>
      _departure.add(Duration(days: selection.tripDurationDays));

  /// What to search for, and remembers where to. Null when both airports are
  /// the same. [cityOf] names the city of an airport.
  FlightSearchParams? search({required String Function(String code) cityOf}) {
    if (_origin.code == _destination.code) return null;
    final destinationCity = _destination.city ?? cityOf(_destination.code);
    unawaited(_flights.rememberDestination(_destination.code, destinationCity));
    return FlightSearchParams(
      originCode: _origin.code,
      originCity: _origin.city ?? cityOf(_origin.code),
      destinationCode: _destination.code,
      destinationCity: destinationCity,
      departureDate: _departure,
      returnDate: returnDate,
      passengers: _passengers,
      seatClass: _seatClass,
      isRoundTrip: _roundTrip,
      flexibleDepartureMonths: _flexible?.departureMonths ?? const [],
      flexibleTripDurationDays: _flexible?.tripDurationDays ?? 7,
      flexibleWeekendsOnly: _flexible?.weekendsOnly ?? false,
    );
  }
}
