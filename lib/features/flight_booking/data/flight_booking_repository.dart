import 'dart:async';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../notifications/data/notifications_store.dart';
import '../../../models/flight_booking_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/flight_seat_map.dart';
import '../../../models/passport_profile.dart';
import '../../../models/user_model.dart';

/// The seats of a flight and its booking on the server.
class FlightBookingRepository {
  const FlightBookingRepository();

  static ApiService get _api => ApiService.instance;

  /// Null when nobody is signed in.
  UserModel? get user => _api.currentUser;

  /// The passport the customer saved in the account.
  Future<ApiResult<PassportProfile>> passport() => _api.getPassportProfile();

  Future<ApiResult<FlightSeatMap>> seatMap(String flightId) =>
      _api.getFlightSeatMap(flightId);

  /// Whether the customer has no other trip at that time.
  Future<ApiResult<bool>> isFree(FlightModel flight, {DateTime? returnDate}) =>
      _api.checkFlightAvailability(
        departureDate: flight.departureTime,
        arrivalDate: flight.arrivalTime,
        returnDate: returnDate,
      );

  /// Keeps [seats] for the customer while they pay.
  Future<ApiResult<void>> hold(String flightId, List<String> seats) =>
      _api.reserveFlightSeats(flightId: flightId, seats: seats);

  Future<ApiResult<void>> release(String flightId) =>
      _api.releaseFlightSeatReservation(flightId);

  /// Books the flight of [draft], which is paid.
  Future<ApiResult<FlightBookingConfirmation>> confirm(
          FlightBookingDraft draft) =>
      _api.confirmFlightBooking(
        flightId: draft.flight.listingId ?? draft.flight.id,
        seats: draft.seats,
        seatClass: draft.seatClass,
        returnDate: draft.returnDate,
        extras: draft.extras,
        paymentAttemptId: draft.paymentAttemptId,
        bookingCurrencyCode: draft.currencyCode,
        bookingDisplayAmount: draft.totalPrice,
        passengers: [for (final traveler in draft.travelers) traveler.toJson()],
      );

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
