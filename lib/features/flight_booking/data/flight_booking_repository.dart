import 'dart:async';

import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../core/booking/booking_changes.dart';
import '../../../core/booking/paid_request.dart';
import '../../../core/services/api_result.dart';
import '../../notifications/data/notifications_store.dart';
import '../../profile/data/profile_repository.dart';
import '../../../models/flight_booking_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/flight_seat_map.dart';
import '../../../models/passport_profile.dart';
import '../../../models/user_model.dart';

/// The seats of a flight and its booking on the server.
class FlightBookingRepository {
  const FlightBookingRepository();

  static ApiClient get _api => ApiClient.instance;

  /// Null when nobody is signed in.
  UserModel? get user => Session.instance.user;

  /// The passport the customer saved in the account.
  Future<ApiResult<PassportProfile>> passport() =>
      const ProfileRepository().passport();

  Future<ApiResult<FlightSeatMap>> seatMap(String flightId) =>
      _api.request((http) async {
        final answer = await http.get(_seats(flightId));
        return FlightSeatMap.fromJson(
            Map<String, dynamic>.from(answer.data as Map));
      });

  static String _seats(String flightId) => '/flights/$flightId/seats';

  /// Whether the customer has no other trip at that time.
  Future<ApiResult<bool>> isFree(FlightModel flight, {DateTime? returnDate}) =>
      _api.request((http) async {
        final answer = await http.get('/trips/availability', queryParameters: {
          'departure_date': _moment(flight.departureTime),
          'arrival_date': _moment(flight.arrivalTime),
          if (returnDate != null) 'return_date': _moment(returnDate),
        });
        return answer.data['available'] == true;
      });

  static String _moment(DateTime time) => time.toUtc().toIso8601String();

  /// Keeps [seats] for the customer while they pay.
  Future<ApiResult<void>> hold(String flightId, List<String> seats) =>
      _api.send((http) =>
          http.post('${_seats(flightId)}/reserve', data: {'seats': seats}));

  Future<ApiResult<void>> release(String flightId) =>
      _api.send((http) => http.delete('${_seats(flightId)}/reserve'));

  /// Books the flight of [draft], which is paid.
  Future<ApiResult<FlightBookingConfirmation>> confirm(
      FlightBookingDraft draft) async {
    final payment = draft.paymentAttemptId;
    final result = await paidRequest(payment, (http) async {
      final answer = await http.post('/bookings/confirm', data: {
        if (draft.travelers.isNotEmpty)
          'passengers': [
            for (final traveler in draft.travelers) traveler.toJson(),
          ],
        'flight_id': draft.flight.listingId ?? draft.flight.id,
        'seats': draft.seats,
        'seat_class': draft.seatClass,
        'extras': draft.extras,
        'booking_currency': draft.currencyCode.toUpperCase(),
        'booking_display_amount': draft.totalPrice,
        if (payment != null) 'payment_attempt_id': payment,
        if (draft.returnDate != null) 'return_date': _moment(draft.returnDate!),
      });
      return FlightBookingConfirmation.fromJson(
          Map<String, dynamic>.from(answer.data as Map));
    });
    if (result.isSuccess) BookingChanges.instance.report();
    return result;
  }

  /// Tells the customer about the booking on the notifications page.
  void announce({
    required String title,
    required String subtitle,
    required String reference,
  }) =>
      unawaited(NotificationsStore.instance.refreshAfterBooking(
        title: title,
        subtitle: subtitle,
        bookingRef: reference,
      ));
}
