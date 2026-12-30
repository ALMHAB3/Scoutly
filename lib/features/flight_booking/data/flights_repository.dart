import 'package:flutter/foundation.dart';

import '../../../core/services/api_service.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/flight_model.dart';
import '../../../models/flight_search.dart';
import '../../price_alerts/data/price_alerts_store.dart';
import 'flight_search_history.dart';

/// What a search found. It [isPartial] when some of the providers are silent.
typedef FlightAnswer = ({List<FlightModel> flights, bool isPartial});

/// Flights and airports from the server. What reads them throws without a
/// connection.
class FlightsRepository {
  const FlightsRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

  static ApiService get _api => ApiService.instance;

  Future<FlightAnswer> search(FlightSearchParams params) async {
    var warnings = const <String>[];
    final flights = await _api.searchFlights(
      originCode: params.originCode,
      destinationCode: params.destinationCode,
      originCity: params.originCity,
      destinationCity: params.destinationCity,
      departureDate: params.departureDate,
      returnDate: params.returnDate,
      isRoundTrip: params.isRoundTrip,
      adults: params.passengers,
      seatClass: params.seatClass,
      flexibleDepartureMonths: params.flexibleDepartureMonths,
      flexibleTripDurationDays: params.flexibleTripDurationDays,
      flexibleWeekendsOnly: params.flexibleWeekendsOnly,
      onWarnings: (found) => warnings = found,
    );
    return (flights: flights, isPartial: warnings.isNotEmpty);
  }

  /// Airports by code, name or city; the usual ones for an empty [query].
  Future<List<AirportOption>> airports(String query) =>
      _api.searchAirports(query);

  /// The airport closest to the phone. Null when the phone does not tell
  /// where it is, or when no airport is known around it.
  Future<AirportOption?> nearestAirport() async {
    try {
      final position = await _location.getPosition();
      return AirportOption.nearestTo(position.latitude, position.longitude);
    } on CurrentLocationException catch (error) {
      debugPrint('Flight origin left as default: ${error.reason}');
      return null;
    }
  }

  /// Offers this destination again the next time.
  Future<void> rememberDestination(String code, String city) =>
      FlightSearchHistory.saveDestination(code, city);

  /// Tells the customer, under [title], about watched flights that got
  /// cheaper.
  Future<void> checkPrices(List<FlightModel> flights,
          {required String title}) async =>
      PriceAlertsStore.instance.checkResults(flights, promoTitle: title);
}
