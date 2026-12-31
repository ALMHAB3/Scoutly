import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../models/booking_model.dart';
import '../../../models/transfer_model.dart';
import '../../../models/trip_model.dart';
import '../data/trips_repository.dart';
import 'trip_item.dart';

export 'trip_item.dart';

enum TripFilter {
  all,
  flights,
  hotels,
  cars,
  tours,
  transfers;

  bool accepts(TripItem item) => switch (this) {
        all => true,
        flights => item.kind == TripKind.flight,
        hotels => item.kind == TripKind.hotel,
        cars => item.kind == TripKind.car,
        tours => item.kind == TripKind.tour,
        transfers => item.kind == TripKind.transfer,
      };
}

/// Everything the customer booked, by state and kind. It reads the trips again
/// when something is booked or cancelled anywhere in the app.
class MyTripsViewModel extends ViewModel {
  MyTripsViewModel({
    TripsRepository trips = const TripsRepository(),
    DateTime Function() clock = DateTime.now,
  })  : _trips = trips,
        _clock = clock {
    _trips.changes.addListener(reload);
  }

  final TripsRepository _trips;
  final DateTime Function() _clock;

  List<TripModel> _flights = const [];
  List<BookingModel> _bookings = const [];
  List<TransferModel> _transfers = const [];
  int _readings = 0;

  bool get isLoading => _loading;
  bool _loading = false;

  /// Some of the trips are missing.
  bool get loadFailed => _loadFailed;
  bool _loadFailed = false;

  bool get isSignedIn => _trips.isSignedIn;

  TripTab get tab => _tab;
  TripTab _tab = TripTab.upcoming;
  set tab(TripTab tab) {
    _tab = tab;
    notifyListeners();
  }

  TripFilter get filter => _filter;
  TripFilter _filter = TripFilter.all;
  set filter(TripFilter filter) {
    _filter = filter;
    notifyListeners();
  }

  /// Of the chosen kind, in any state.
  Iterable<TripItem> get _items {
    final now = _clock();
    return [
      for (final flight in _flights) TripItem.ofFlight(flight, now),
      for (final booking in _bookings) TripItem.ofBooking(booking, now),
      for (final transfer in _transfers)
        if (TripItem.ofTransfer(transfer, now) case final item?) item,
    ].where(_filter.accepts);
  }

  int countFor(TripTab tab) =>
      _items.where((item) => item.status == tab).length;

  /// What is still to come starts with the soonest, the past with the latest.
  List<TripItem> get visibleItems {
    final soonestFirst = _tab == TripTab.upcoming || _tab == TripTab.active;
    return _items.where((item) => item.status == _tab).toList()
      ..sort((a, b) => soonestFirst
          ? a.start.compareTo(b.start)
          : b.start.compareTo(a.start));
  }

  Future<void> reload() async {
    final reading = ++_readings;
    _loading = true;
    _loadFailed = false;
    notifyListeners();
    final (flights, bookings, transfers) =
        await (_trips.flights(), _trips.bookings(), _trips.transfers()).wait;
    // Only the answers to the latest question count.
    if (reading != _readings) return;
    _flights = flights.data ?? const [];
    _bookings = bookings.data ?? const [];
    _transfers = transfers.data ?? const [];
    if (flights.isSuccess) unawaited(_trips.showOnLockScreen(_flights));
    _loadFailed =
        flights.isFailure || bookings.isFailure || transfers.isFailure;
    _loading = false;
    notifyListeners();
  }

  /// Reads the trips again after a pull. Those without an answer stay as they
  /// are; false when there were some.
  Future<bool> refresh() async {
    if (_loading) return true;
    final reading = ++_readings;
    final (flights, bookings, transfers) =
        await (_trips.flights(), _trips.bookings(), _trips.transfers()).wait;
    if (reading != _readings) return true;
    _flights = flights.data ?? _flights;
    _bookings = bookings.data ?? _bookings;
    _transfers = transfers.data ?? _transfers;
    if (flights.isSuccess) unawaited(_trips.showOnLockScreen(_flights));
    notifyListeners();
    return flights.isSuccess && bookings.isSuccess && transfers.isSuccess;
  }

  @override
  void dispose() {
    _trips.changes.removeListener(reload);
    super.dispose();
  }
}
