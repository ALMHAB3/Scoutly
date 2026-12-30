import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../core/booking/booking_changes.dart';
import '../../../core/live/trip_live_activity.dart';
import '../../../core/services/api_result.dart';
import '../../../models/booking_model.dart';
import '../../../models/notification_item.dart';
import '../../../models/transfer_model.dart';
import '../../../models/trip_model.dart';
import '../../notifications/data/notifications_store.dart';

/// What the customer booked: flights, then hotels, cars, tours, offers and
/// visas, then rides.
class TripsRepository {
  const TripsRepository();

  /// Tells when something was booked or cancelled anywhere in the app.
  Listenable get changes => BookingChanges.instance;

  bool get isSignedIn => Session.instance.user != null;

  String? get customerName => Session.instance.user?.name;

  Future<ApiResult<List<TripModel>>> flights() =>
      _mine('/trips', 'trips', TripModel.fromJson);

  Future<ApiResult<List<BookingModel>>> bookings() =>
      _mine('/bookings', 'bookings', BookingModel.fromJson);

  Future<ApiResult<List<TransferModel>>> transfers() =>
      _mine('/transfers', 'transfers', TransferModel.fromJson);

  /// A guest has none.
  static Future<ApiResult<List<T>>> _mine<T>(String path, String key,
      T Function(Map<String, dynamic> row) read) async {
    if (await Session.instance.tokens.read() == null) {
      return ApiResult.success(const []);
    }
    return ApiClient.instance.list(path, key, read);
  }

  /// Keeps the flight card of the lock screen current (iOS).
  Future<void> showOnLockScreen(List<TripModel> flights) =>
      TripLiveActivity.sync(flights);

  /// Reads the flights only where there is such a card.
  Future<void> refreshLockScreen() async {
    if (!TripLiveActivity.isSupported) return;
    if ((await flights()).data case final trips?) await showOnLockScreen(trips);
  }

  Future<ApiResult<void>> cancelFlight(TripModel trip) =>
      _cancel('/trips/${trip.id}');

  Future<ApiResult<void>> cancelBooking(BookingModel booking) =>
      _cancel('/bookings/${Uri.encodeComponent(booking.id)}');

  static Future<ApiResult<void>> _cancel(String path) async {
    final result = await ApiClient.instance.send((http) => http.delete(path));
    if (result.isSuccess) BookingChanges.instance.report();
    return result;
  }

  /// Lists a cancelled trip among the notifications.
  Future<void> noteCancelled(
          {required String title, required String subtitle}) =>
      NotificationsStore.instance
          .add(kind: NotifKind.cancel, title: title, subtitle: subtitle);
}
