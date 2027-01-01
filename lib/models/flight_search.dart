import 'flight_model.dart';
import 'hotel_search.dart' show nightsBetween;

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

  /// The same search on [day], no longer flexible. The way back stays, unless
  /// it would come first: then the trip stays as long as it was.
  FlightSearchParams onDay(DateTime day) {
    final leaving = DateTime(day.year, day.month, day.day);
    var back = returnDate;
    if (back != null && (isFlexible || back.isBefore(leaving))) {
      final days = isFlexible
          ? flexibleTripDurationDays
          : nightsBetween(departureDate, back);
      back = DateTime(leaving.year, leaving.month, leaving.day + days);
    }
    return _on(leaving, back);
  }

  /// The same search with the way back on [day], no longer flexible.
  FlightSearchParams backOn(DateTime day) =>
      _on(departureDate, DateTime(day.year, day.month, day.day));

  FlightSearchParams _on(DateTime day, DateTime? back) => FlightSearchParams(
        originCode: originCode,
        originCity: originCity,
        destinationCode: destinationCode,
        destinationCity: destinationCity,
        departureDate: day,
        returnDate: back,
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
