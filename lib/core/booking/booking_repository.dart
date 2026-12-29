import 'dart:async';

import '../../features/notifications/data/notifications_store.dart';
import '../../models/booking_model.dart';
import '../services/api_result.dart';
import '../services/api_service.dart';

/// Bookings of cars, hotels and landmarks on the server.
class BookingRepository {
  const BookingRepository();

  static ApiService get _api => ApiService.instance;

  /// Whether the customer has no other booking of this type in that time.
  Future<ApiResult<bool>> isFree(BookingModel booking) =>
      _api.checkBookingAvailability(
        type: booking.type,
        title: booking.title,
        startDate: booking.date,
        endDate: booking.endDate!,
      );

  /// [paymentAttemptId] names the payment that covers the booking.
  Future<ApiResult<BookingModel>> create(BookingModel booking,
          {int? paymentAttemptId}) =>
      _api.createBooking(booking, paymentAttemptId: paymentAttemptId);

  /// Shows the booking among the customer's notifications.
  void announce(BookingModel booking, {required String title}) =>
      unawaited(NotificationsStore.instance.refreshAfterBooking(
        title: title,
        subtitle: booking.title,
        bookingRef: booking.refCode ?? '',
      ));
}
