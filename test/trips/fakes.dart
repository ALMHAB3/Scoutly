import 'package:flutter/foundation.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/trips/data/trip_plan_repository.dart';
import 'package:scoutly/features/trips/data/trips_repository.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/transfer_model.dart';
import 'package:scoutly/models/travel_preferences.dart';
import 'package:scoutly/models/trip_model.dart';

TripModel flight({
  int id = 41,
  DateTime? leaves,
  DateTime? lands,
  DateTime? back,
  String status = 'upcoming',
  double? price,
  double? paid,
  String? reference,
}) =>
    TripModel(
      id: id,
      originCode: 'MJI',
      originCity: 'Tripoli',
      destinationCode: 'TUN',
      destinationCity: 'Tunis',
      departureDate: leaves ?? DateTime.now().add(const Duration(days: 12)),
      arrivalDate: lands,
      returnDate: back,
      flightNumber: 'ZT410',
      isDirect: true,
      status: status,
      price: price,
      bookingDisplayAmount: paid,
      bookingCurrencyCode: 'LYD',
      bookingRef: reference,
    );

BookingModel booking({
  String id = '82',
  BookingType type = BookingType.hotel,
  DateTime? date,
  DateTime? end,
  String status = 'upcoming',
}) =>
    BookingModel(
      id: id,
      type: type,
      title: 'Harbor Hotel',
      subtitle: 'Tunis',
      date: date ?? DateTime.now().add(const Duration(days: 14)),
      endDate: end,
      status: status,
    );

TransferModel transfer({DateTime? pickup, bool withoutTime = false}) =>
    TransferModel(
      id: 'transfer-8',
      vehicleType: 'sedan',
      vehicleName: 'City car',
      maxPassengers: 3,
      maxLuggage: 2,
      price: 24,
      pickupLocation: 'Airport',
      dropoffLocation: 'Hotel',
      pickupTime: withoutTime
          ? null
          : pickup ?? DateTime.now().add(const Duration(days: 3)),
      durationMinutes: 45,
      providerName: 'Partner Ride',
    );

class FakeTripsRepository implements TripsRepository {
  List<TripModel> storedFlights = [];
  List<BookingModel> storedBookings = [];
  List<TransferModel> storedTransfers = [];

  /// Which of flights, bookings, transfers and cancel are refused.
  final failing = <String>{};
  final calls = <String>[];
  final onLockScreen = <List<TripModel>>[];
  final changed = ValueNotifier(0);

  @override
  Listenable get changes => changed;

  @override
  bool isSignedIn = true;

  @override
  String? customerName = 'Omar Benali';

  Future<ApiResult<T>> _answer<T>(String call, T data) async {
    calls.add(call);
    return failing.contains(call.split(' ').first)
        ? ApiResult.failure('$call refused')
        : ApiResult.success(data);
  }

  @override
  Future<ApiResult<List<TripModel>>> flights() =>
      _answer('flights', storedFlights);

  @override
  Future<ApiResult<List<BookingModel>>> bookings() =>
      _answer('bookings', storedBookings);

  @override
  Future<ApiResult<List<TransferModel>>> transfers() =>
      _answer('transfers', storedTransfers);

  @override
  Future<void> refreshLockScreen() async {}

  @override
  Future<void> showOnLockScreen(List<TripModel> flights) async =>
      onLockScreen.add(flights);

  @override
  Future<ApiResult<void>> cancelFlight(TripModel trip) =>
      _answer('cancel flight ${trip.id}', null);

  @override
  Future<ApiResult<void>> cancelBooking(BookingModel booking) =>
      _answer('cancel booking ${booking.id}', null);

  @override
  Future<void> noteCancelled(
          {required String title, required String subtitle}) async =>
      calls.add('note $title $subtitle');
}

class FakeTripPlanRepository implements TripPlanRepository {
  TravelPreferences? preferences;
  Map<String, dynamic>? answer = {'type': 'itinerary', 'days': []};
  final asked = <String>[];

  @override
  Future<ApiResult<TravelPreferences>> savedPreferences() async =>
      preferences == null
          ? ApiResult.failure('down')
          : ApiResult.success(preferences);

  @override
  Future<ApiResult<Map<String, dynamic>>> plan({
    required String city,
    required int days,
    required TravelPreferences preferences,
    DateTime? startDate,
  }) async {
    asked.add('$city $days ${preferences.travelPace} $startDate');
    return answer == null
        ? ApiResult.failure('over')
        : ApiResult.success(answer);
  }
}
