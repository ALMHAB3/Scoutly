import 'package:flutter/foundation.dart';

import '../../../core/live/trip_live_activity.dart';
import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/booking_model.dart';
import '../../../models/notification_item.dart';
import '../../../models/transfer_model.dart';
import '../../../models/trip_model.dart';
import '../../notifications/data/notifications_store.dart';

/// What the customer booked: flights, then hotels, cars, tours, offers and
/// visas, then rides.
class TripsRepository {
  const TripsRepository();

  static ApiService get _api => ApiService.instance;

  static final _changes = Listenable.merge([
    ApiService.flightTripsRevision,
    ApiService.bookingsRevision,
    ApiService.transfersRevision,
  ]);

  /// Tells when something was booked or cancelled anywhere in the app.
  Listenable get changes => _changes;

  bool get isSignedIn => _api.currentUser != null;

  Future<ApiResult<List<TripModel>>> flights() => _api.getMyFlightTrips();

  Future<ApiResult<List<BookingModel>>> bookings() => _api.getMyBookings();

  Future<ApiResult<List<TransferModel>>> transfers() => _api.getMyTransfers();

  /// Keeps the flight card of the lock screen current (iOS).
  Future<void> showOnLockScreen(List<TripModel> flights) =>
      TripLiveActivity.sync(flights);

  Future<ApiResult<void>> cancelFlight(TripModel trip) =>
      _api.cancelFlightTrip(trip);

  Future<ApiResult<void>> cancelBooking(BookingModel booking) =>
      _api.cancelBooking(booking);

  /// Lists a cancelled trip among the notifications.
  Future<void> noteCancelled(
          {required String title, required String subtitle}) =>
      NotificationsStore.instance
          .add(kind: NotifKind.cancel, title: title, subtitle: subtitle);
}
