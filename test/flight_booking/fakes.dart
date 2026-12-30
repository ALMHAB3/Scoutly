import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/price_comparison.dart';
import 'package:scoutly/features/flight_booking/data/flight_booking_repository.dart';
import 'package:scoutly/features/flight_booking/data/flights_repository.dart';
import 'package:scoutly/models/exchange_rates.dart';
import 'package:scoutly/models/flight_booking_model.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/flight_search.dart';
import 'package:scoutly/models/flight_seat_map.dart';
import 'package:scoutly/models/passport_profile.dart';
import 'package:scoutly/models/user_model.dart';

FlightModel flight(String id, [Map<String, Object?> more = const {}]) =>
    FlightModel.fromJson({
      'id': 'partner-$id',
      'partner_listing_id': int.tryParse(id),
      'airline': 'Scoutly Air',
      'flight_number': 'ZT $id',
      'origin_code': 'MRA',
      'origin_city': 'Misrata',
      'destination_code': 'MJI',
      'destination_city': 'Tripoli',
      'departure_time': '2027-09-05T06:14:00',
      'arrival_time': '2027-09-05T07:03:00',
      'economy_price': 138,
      'seats_available': 24,
      ...more,
    });

FlightSearchParams search({
  int passengers = 1,
  String seatClass = 'economy',
  DateTime? returnDate,
}) =>
    FlightSearchParams(
      originCode: 'MRA',
      originCity: 'Misrata',
      destinationCode: 'MJI',
      destinationCity: 'Tripoli',
      departureDate: DateTime(2027, 9, 5),
      returnDate: returnDate,
      isRoundTrip: returnDate != null,
      passengers: passengers,
      seatClass: seatClass,
    );

/// Four rows in two cabins; extra legroom in the last one.
FlightSeatMap cabins({
  Set<String> occupied = const {'1B'},
  int economySeats = 25,
  Map<String, double> extras = const {
    'extra_baggage': 18,
    'flexible_ticket': 12,
  },
}) =>
    FlightSeatMap(
      rowCount: 4,
      seatLetters: const ['A', 'B', 'C', 'D'],
      extraLegroomRows: const {4},
      occupiedSeats: occupied,
      fares: [
        FlightSeatFare(
          id: 'economy',
          label: 'Economy',
          price: 138,
          availableSeats: economySeats,
          sharedInventory: false,
        ),
        const FlightSeatFare(
          id: 'business',
          label: 'Business',
          price: 331,
          availableSeats: 2,
          sharedInventory: false,
        ),
      ],
      cabins: const [
        FlightSeatCabin(
          id: 'front',
          name: 'Front',
          rows: [1, 2],
          totalSeats: 8,
          availableSeats: 7,
        ),
        FlightSeatCabin(
          id: 'back',
          name: 'Back',
          rows: [3, 4],
          totalSeats: 8,
          availableSeats: 8,
        ),
      ],
      extraLegroomFee: 22,
      taxRate: .12,
      bookingFee: 8,
      extras: extras,
    );

/// One euro is two dollars.
PriceComparison comparison() => PriceComparison(
      clock: () => DateTime.utc(2026, 11, 1, 12),
      loadRates: () async => ExchangeRates(
        fetchedAt: DateTime.utc(2026, 11, 1, 12),
        rates: {'EUR': ExchangeRate(0.5, DateTime.utc(2026, 11, 1, 12))},
      ),
    );

AirportOption airport(String code, String city) => AirportOption(
    code: code, city: city, airportName: '$city airport', country: 'Libya');

class FakeFlightsRepository implements FlightsRepository {
  final calls = <String>[];

  Future<FlightAnswer> Function(FlightSearchParams params) onSearch =
      (_) async => (flights: [flight('81')], isPartial: false);
  Future<List<AirportOption>> Function(String query) onAirports =
      (_) async => [airport('TUN', 'Tunis')];

  /// The airport next to the phone.
  Future<AirportOption?> Function() onNearest = () async => null;

  @override
  Future<FlightAnswer> search(FlightSearchParams params) {
    final day = params.departureDate;
    calls.add('search ${params.originCode} ${params.destinationCode} '
        '${day.month}/${day.day}');
    return onSearch(params);
  }

  @override
  Future<List<AirportOption>> airports(String query) {
    calls.add('airports $query');
    return onAirports(query);
  }

  @override
  Future<AirportOption?> nearestAirport() => onNearest();

  @override
  Future<void> rememberDestination(String code, String city) async =>
      calls.add('remember $code $city');

  @override
  Future<void> checkPrices(List<FlightModel> flights,
          {required String title}) async =>
      calls.add('prices of ${flights.length}: $title');
}

class FakeFlightBookingRepository implements FlightBookingRepository {
  final calls = <String>[];

  Future<ApiResult<FlightSeatMap>> Function() onSeats =
      () async => ApiResult.success(cabins());
  ApiResult<PassportProfile> onPassport = ApiResult.failure('none');
  ApiResult<bool> free = ApiResult.success(true);
  ApiResult<void> held = ApiResult.success(null);
  ApiResult<void> released = ApiResult.success(null);
  Future<ApiResult<FlightBookingConfirmation>> Function(
      FlightBookingDraft draft) onConfirm = (_) async => ApiResult.failure('');

  @override
  UserModel? user = UserModel.fromJson(const {
    'id': 1,
    'name': 'Salem',
    'email': 'a@example.com',
    'phone': '0911234567',
    'role': 'customer',
  });

  @override
  Future<ApiResult<PassportProfile>> passport() async => onPassport;

  @override
  Future<ApiResult<FlightSeatMap>> seatMap(String flightId) {
    calls.add('seats $flightId');
    return onSeats();
  }

  @override
  Future<ApiResult<bool>> isFree(FlightModel flight,
      {DateTime? returnDate}) async {
    calls.add('free');
    return free;
  }

  @override
  Future<ApiResult<void>> hold(String flightId, List<String> seats) async {
    calls.add('hold $flightId $seats');
    return held;
  }

  @override
  Future<ApiResult<void>> release(String flightId) async {
    calls.add('release $flightId');
    return released;
  }

  @override
  Future<ApiResult<FlightBookingConfirmation>> confirm(
      FlightBookingDraft draft) {
    calls.add('confirm');
    return onConfirm(draft);
  }

  @override
  void announce({
    required String title,
    required String subtitle,
    required String reference,
  }) =>
      calls.add('announce $title: $subtitle $reference');
}
