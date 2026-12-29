import 'package:scoutly/core/booking/booking_repository.dart';
import 'package:scoutly/core/booking/charge.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';

class FakeBookingRepository implements BookingRepository {
  ApiResult<bool> free = ApiResult.success(true);

  /// Null means the server repeats the booking it was sent.
  ApiResult<BookingModel>? answer;
  final calls = <String>[];
  BookingModel? created;

  @override
  Future<ApiResult<bool>> isFree(BookingModel booking) async {
    calls.add('free');
    return free;
  }

  @override
  Future<ApiResult<BookingModel>> create(BookingModel booking,
      {int? paymentAttemptId}) async {
    calls.add('create paid by $paymentAttemptId');
    created = booking;
    return answer ?? ApiResult.success(booking);
  }

  @override
  void announce(BookingModel booking, {required String title}) =>
      calls.add('announce $title: ${booking.title} ${booking.refCode}');
}

/// Stands for the payment page and remembers what it was opened for.
class FakeCheckout {
  final asked = <String>[];

  /// Null means the customer left the page.
  PaymentAttemptReceipt? receipt =
      const PaymentAttemptReceipt(attemptId: 7, paid: true, status: 'success');

  Future<PaymentAttemptReceipt?> call({
    required Charge charge,
    required String description,
    required String reference,
  }) async {
    asked.add('${charge.amount} ${charge.currency} $description');
    return receipt;
  }
}
