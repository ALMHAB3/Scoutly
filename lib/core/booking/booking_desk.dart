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
typedef BookingSaver = Future<T> Function<T>(Future<T> Function() save);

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

/// The steps of every booking: asks whether the dates are free, takes the
/// payment and makes the booking. Without a [charge] nothing has to be paid.
/// [save] may answer with the number the server gave the booking.
Future<BookingResult> takeBooking({
  required String reference,
  required String description,
  required Future<ApiResult<bool>> Function() isFree,
  required Checkout checkout,
  required Future<ApiResult<String>> Function(int? attemptId) save,
  Charge? charge,
  BookingSaver? saving,
}) async {
  BookingResult ended(BookingOutcome outcome,
          {String? error, int? attemptId}) =>
      (
        outcome: outcome,
        reference: reference,
        error: error,
        attemptId: attemptId,
      );

  final free = await isFree();
  if (free.isFailure) {
    return ended(BookingOutcome.failed, error: free.errorMessage);
  }
  if (free.data != true) return ended(BookingOutcome.taken);

  int? attemptId;
  if (charge != null) {
    final receipt = await checkout(
      charge: charge,
      description: description,
      reference: reference,
    );
    if (receipt == null || !receipt.paid) return ended(BookingOutcome.unpaid);
    attemptId = receipt.attemptId;
  }

  Future<ApiResult<String>> send() => save(attemptId);
  final saved = await (saving == null ? send() : saving(send));
  if (saved.isFailure) {
    return ended(BookingOutcome.failed,
        error: saved.errorMessage, attemptId: attemptId);
  }
  final given = saved.data ?? '';
  return (
    outcome: BookingOutcome.booked,
    reference: given.isEmpty ? reference : given,
    error: null,
    attemptId: attemptId,
  );
}

/// Books cars, hotels and landmarks.
class BookingDesk {
  const BookingDesk({BookingRepository bookings = const BookingRepository()})
      : _bookings = bookings;

  final BookingRepository _bookings;

  /// [confirmedTitle] heads the notification about the booking.
  Future<BookingResult> book(
    BookingModel booking, {
    Charge? charge,
    required Checkout checkout,
    required String confirmedTitle,
    BookingSaver? saving,
  }) async {
    final result = await takeBooking(
      reference: booking.refCode ?? '',
      description: booking.title,
      isFree: () => _bookings.isFree(booking),
      charge: charge,
      checkout: checkout,
      saving: saving,
      save: (attemptId) async {
        final created =
            await _bookings.create(booking, paymentAttemptId: attemptId);
        return created.isFailure
            ? ApiResult.failure(created.errorMessage ?? '')
            : ApiResult.success(created.data?.refCode ?? '');
      },
    );
    if (result.outcome == BookingOutcome.booked) {
      _bookings.announce(booking, title: confirmedTitle);
    }
    return result;
  }
}

/// A new booking number, such as `ZT-H-12345678` for a hotel.
String newBookingReference(String kind) =>
    'ZT-$kind-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
