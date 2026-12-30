import 'flight_model.dart';

/// What the customer looks for: where to, when, and for how many.
class FlightSearchParams {
  final String originCode;
  final String originCity;
  final String destinationCode;
  final String destinationCity;
  final DateTime departureDate;
  final DateTime? returnDate;
  final int passengers;
  final String seatClass; // 'economy' | 'business' | 'first'
  final bool isRoundTrip;
  final List<DateTime> flexibleDepartureMonths;
  final int flexibleTripDurationDays;
  final bool flexibleWeekendsOnly;

  const FlightSearchParams({
    required this.originCode,
    required this.originCity,
    required this.destinationCode,
    required this.destinationCity,
    required this.departureDate,
    this.returnDate,
    this.passengers = 1,
    this.seatClass = 'economy',
    this.isRoundTrip = false,
    this.flexibleDepartureMonths = const [],
    this.flexibleTripDurationDays = 7,
    this.flexibleWeekendsOnly = false,
  });

  bool get isFlexible => flexibleDepartureMonths.isNotEmpty;

  /// The same search on [day], no longer flexible.
  FlightSearchParams onDay(DateTime day) => FlightSearchParams(
        originCode: originCode,
        originCity: originCity,
        destinationCode: destinationCode,
        destinationCity: destinationCity,
        departureDate: DateTime(day.year, day.month, day.day),
        returnDate: returnDate,
        passengers: passengers,
        seatClass: seatClass,
        isRoundTrip: isRoundTrip,
      );
}

/// What the search form starts with; the rest keeps its usual value.
class FlightSearchRouteArgs {
  final String? originCode;
  final String? originCity;
  final String? destinationCode;
  final String? destinationCity;
  final bool roundTrip;
  final DateTime? departureDate;
  final DateTime? returnDate;
  final int? passengers;
  final String? seatClass;

  const FlightSearchRouteArgs({
    this.originCode,
    this.originCity,
    this.destinationCode,
    this.destinationCity,
    this.roundTrip = false,
    this.departureDate,
    this.returnDate,
    this.passengers,
    this.seatClass,
  });

  FlightSearchRouteArgs.of(FlightSearchParams search)
      : originCode = search.originCode,
        originCity = search.originCity,
        destinationCode = search.destinationCode,
        destinationCity = search.destinationCity,
        roundTrip = search.isRoundTrip,
        departureDate = search.departureDate,
        returnDate = search.returnDate,
        passengers = search.passengers,
        seatClass = search.seatClass;
}

enum FlightSort { cheapest, fastest }

/// The flight the customer chose among the results of [search].
typedef FlightChoice = ({FlightModel flight, FlightSearchParams search});
