import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/trip_model.dart';
import '../../flight_booking/view_models/ticket_saving.dart';
import '../data/trips_repository.dart';

/// One booked flight.
class TripDetailsViewModel extends ViewModel with TicketSaving {
  TripDetailsViewModel(this._trip,
      {TripsRepository trips = const TripsRepository()})
      : _trips = trips;

  TripModel get trip => _trip;
  TripModel _trip;
  final TripsRepository _trips;

  bool get canCancel => trip.status == 'upcoming';

  /// A booked flight can be printed, a cancelled one is no longer valid.
  bool get hasTicket =>
      (trip.bookingRef ?? '').isNotEmpty &&
      trip.arrivalDate != null &&
      trip.status != 'cancelled';

  /// The names of the travelers stay with the airline.
  String get bookedBy => _trips.customerName?.trim() ?? '';

  bool get isCancelling => _cancelling;
  bool _cancelling = false;

  /// Reads the flight again after a pull. False when it was not among the
  /// answers.
  Future<bool> refresh() async {
    final now = (await _trips.flights())
        .data
        ?.where((other) => other.id == trip.id)
        .firstOrNull;
    if (now == null) return false;
    _trip = now;
    notifyListeners();
    return true;
  }

  /// [note] is the title among the notifications. Null when a request is
  /// still running.
  Future<ApiResult<void>?> cancel({required String note}) async {
    if (_cancelling) return null;
    _cancelling = true;
    notifyListeners();
    final result = await _trips.cancelFlight(trip);
    _cancelling = false;
    notifyListeners();
    if (result.isSuccess) {
      await _trips.noteCancelled(
        title: note,
        subtitle: '${trip.originCode} → ${trip.destinationCode}',
      );
    }
    return result;
  }
}
