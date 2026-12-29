import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/booking_model.dart';
import '../data/trips_repository.dart';

/// Cancels a hotel, a car, a tour or an offer.
class BookingDetailsViewModel extends ViewModel {
  BookingDetailsViewModel(this.booking,
      {TripsRepository trips = const TripsRepository()})
      : _trips = trips;

  final BookingModel booking;
  final TripsRepository _trips;

  bool get isCancelling => _cancelling;
  bool _cancelling = false;

  /// Null when a request is still running.
  Future<ApiResult<void>?> cancel() async {
    if (_cancelling) return null;
    _cancelling = true;
    notifyListeners();
    final result = await _trips.cancelBooking(booking);
    _cancelling = false;
    notifyListeners();
    return result;
  }
}
