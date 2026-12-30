import 'package:flutter/foundation.dart';

import '../../../core/booking/booking_desk.dart';
import '../../../core/booking/charge.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/transfer_model.dart';
import '../data/transfers_repository.dart';
import 'taxi_route_view_model.dart';

/// The second and third step of a taxi booking: the rides for a route, and
/// paying for one of them.
class TaxiRidesViewModel extends ViewModel {
  TaxiRidesViewModel(
      {TransfersRepository transfers = const TransfersRepository()})
      : _transfers = transfers;

  final TransfersRepository _transfers;

  /// Whether the page shows the rides instead of the route.
  bool get isShown => _shown;
  bool _shown = false;

  bool get isSearching => _searching;
  bool _searching = false;

  /// The rides for the route that was searched, cheapest first.
  List<TransferModel> get rides => _rides;
  List<TransferModel> _rides = const [];

  int get passengers => _passengers;
  int _passengers = 1;

  /// The ride that is being booked.
  String? get bookingId => _bookingId;
  String? _bookingId;

  /// [waiting] covers the page until the rides are there.
  Future<void> search(TaxiRoute route, {BookingSaver? waiting}) async {
    Future<List<TransferModel>> load() => _load(route);
    final found = await (waiting == null ? load() : waiting(load));
    _passengers = route.passengers;
    _rides = [
      for (final ride in found)
        if ((ride.maxPassengers ?? route.passengers) >= route.passengers)
          ride.copyWith(
            pickupLocation: route.from,
            dropoffLocation: route.to,
            pickupTime: route.pickupTime,
            pickupLat: route.pickup.point?.latitude,
            pickupLng: route.pickup.point?.longitude,
            dropoffLat: route.destination.point?.latitude,
            dropoffLng: route.destination.point?.longitude,
          ),
    ];
    _shown = true;
    notifyListeners();
  }

  /// No rides when the answer cannot be read.
  Future<List<TransferModel>> _load(TaxiRoute route) async {
    _searching = true;
    notifyListeners();
    try {
      return await _transfers.rides(
        from: route.pickup.city ?? route.from,
        to: route.destination.city ?? route.to,
        date: route.pickupTime,
        passengers: route.passengers,
      );
    } catch (error) {
      debugPrint('Rides could not be read: $error');
      return const [];
    } finally {
      _searching = false;
      notifyListeners();
    }
  }

  /// Back to the route.
  void hide() {
    _shown = false;
    notifyListeners();
  }

  /// Pays for [ride] and books it. Null while a ride is being booked, and
  /// once one is booked.
  Future<BookingResult?> book(
    TransferModel ride, {
    required Checkout checkout,
    BookingSaver? saving,
  }) async {
    if (_bookingId != null) return null;
    _bookingId = ride.id;
    notifyListeners();
    final reference = newBookingReference('T');
    var booked = false;
    try {
      final result = await takeBooking(
        reference: reference,
        description: '${ride.providerName} - ${ride.vehicleName}',
        isFree: () => _transfers.isFree(ride),
        charge: customerCharge(ride.priceUSD),
        checkout: checkout,
        saving: saving,
        save: (attemptId) async {
          final saved = await _transfers.book(
            ride,
            passengers: _passengers,
            reference: reference,
            paymentAttemptId: attemptId,
          );
          return saved.isFailure
              ? ApiResult.failure(saved.errorMessage ?? '')
              : ApiResult.success(reference);
        },
      );
      booked = result.outcome == BookingOutcome.booked;
      return result;
    } finally {
      if (!booked) _bookingId = null;
      notifyListeners();
    }
  }
}
