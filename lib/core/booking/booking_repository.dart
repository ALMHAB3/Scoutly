import 'dart:async';

import '../../features/notifications/data/notifications_store.dart';
import '../../models/booking_model.dart';
import '../api/api_client.dart';
import '../services/api_result.dart';
import 'booking_changes.dart';
import 'paid_request.dart';

/// Bookings of cars, hotels and landmarks on the server.
class BookingRepository {
  const BookingRepository();

  /// Whether the customer has no other booking of this type in that time.
  Future<ApiResult<bool>> isFree(BookingModel booking) =>
      ApiClient.instance.request((http) async {
        final answer =
            await http.get('/bookings/availability', queryParameters: {
          'type': booking.type.name,
          'title': booking.title,
          'start_date': booking.date.toUtc().toIso8601String(),
          'end_date': booking.endDate!.toUtc().toIso8601String(),
        });
        return answer.data['available'] == true;
      });

  /// [paymentAttemptId] names the payment that covers the booking.
  Future<ApiResult<BookingModel>> create(BookingModel booking,
      {int? paymentAttemptId}) async {
    final result = await paidRequest(paymentAttemptId, (http) async {
      final answer = await http.post('/bookings', data: {
        ...booking.toJson(),
        if (paymentAttemptId != null) 'payment_attempt_id': paymentAttemptId,
      });
      return BookingModel.fromJson(
          answer.data['booking'] as Map<String, dynamic>);
    });
    if (result.isSuccess) BookingChanges.instance.report();
    return result;
  }

  /// Shows the booking among the customer's notifications.
  void announce(BookingModel booking, {required String title}) =>
      unawaited(NotificationsStore.instance.refreshAfterBooking(
        title: title,
        subtitle: booking.title,
        bookingRef: booking.refCode ?? '',
      ));
}
