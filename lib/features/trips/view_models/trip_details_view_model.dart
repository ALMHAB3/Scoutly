import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/trip_model.dart';
import '../data/trips_repository.dart';

/// One booked flight.
class TripDetailsViewModel extends ViewModel {
  TripDetailsViewModel(this.trip,
      {TripsRepository trips = const TripsRepository()})
      : _trips = trips;

  final TripModel trip;
  final TripsRepository _trips;

  bool get canCancel => trip.status == 'upcoming';

  bool get isCancelling => _cancelling;
  bool _cancelling = false;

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
