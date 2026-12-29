import '../../models/booking_model.dart';
import '../../models/payment_attempt_receipt.dart';
import '../services/api_result.dart';
import 'booking_repository.dart';
import 'charge.dart';

/// Opens the checkout, which has screens of its own. Null when the customer
/// left it.
typedef Checkout = Future<PaymentAttemptReceipt?> Function({
  required Charge charge,
  required String description,
  required String reference,
});

/// Runs `save` while the screen shows that the booking is being made.
typedef BookingSaver = Future<ApiResult<BookingModel>> Function(
    Future<ApiResult<BookingModel>> Function() save);

enum BookingOutcome {
  booked,

  /// Nothing is left for these dates.
  soldOut,

  /// The customer has another booking of the same type in that time.
  taken,

  /// The customer left the checkout or the payment was refused.
  unpaid,

  /// The server did not answer or refused the booking.
  failed,
}

/// `reference` is the number of the booking that was made; `attemptId` names
/// a payment that was made although the booking failed.
typedef BookingResult = ({
  BookingOutcome outcome,
  String reference,
  String? error,
  int? attemptId,
});

/// Checks the dates, takes the payment and makes the booking.
class BookingDesk {
  const BookingDesk({BookingRepository bookings = const BookingRepository()})
      : _bookings = bookings;

  final BookingRepository _bookings;

  /// Without a [charge] nothing has to be paid. [confirmedTitle] heads the
  /// notification about the booking.
  Future<BookingResult> book(
    BookingModel booking, {
    Charge? charge,
    required Checkout checkout,
    required String confirmedTitle,
    BookingSaver? saving,
  }) async {
    final reference = booking.refCode ?? '';
    BookingResult ended(BookingOutcome outcome,
            {String? error, int? attemptId}) =>
        (
          outcome: outcome,
          reference: reference,
          error: error,
          attemptId: attemptId,
        );

    final free = await _bookings.isFree(booking);
    if (free.isFailure) {
      return ended(BookingOutcome.failed, error: free.errorMessage);
    }
    if (free.data != true) return ended(BookingOutcome.taken);

    int? attemptId;
    if (charge != null) {
      final receipt = await checkout(
        charge: charge,
        description: booking.title,
        reference: reference,
      );
      if (receipt == null || !receipt.paid) return ended(BookingOutcome.unpaid);
      attemptId = receipt.attemptId;
    }

    Future<ApiResult<BookingModel>> save() =>
        _bookings.create(booking, paymentAttemptId: attemptId);
    final created = await (saving == null ? save() : saving(save));
    if (created.isFailure) {
      return ended(BookingOutcome.failed,
          error: created.errorMessage, attemptId: attemptId);
    }
    _bookings.announce(booking, title: confirmedTitle);
    final given = created.data?.refCode ?? '';
    return (
      outcome: BookingOutcome.booked,
      reference: given.isEmpty ? reference : given,
      error: null,
      attemptId: attemptId,
    );
  }
}

/// A new booking number, such as `ZT-H-12345678` for a hotel.
String newBookingReference(String kind) =>
    'ZT-$kind-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
