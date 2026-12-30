import 'package:dio/dio.dart' show Options;
import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/airports_repository.dart';
import '../../../core/services/current_location_service.dart';
import '../../../core/utils/iso_day.dart';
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

  Future<FlightAnswer> search(FlightSearchParams params) async {
    final months = {
      for (final month in params.flexibleDepartureMonths)
        isoDay(month).substring(0, 7),
    }.toList()
      ..sort();
    final answer = await ApiClient.instance.http.get(
      params.isFlexible ? '/flights/search/flexible' : '/flights/search',
      queryParameters: {
        'origin': params.originCode,
        'destination': params.destinationCode,
        'trip_type': params.isRoundTrip ? 'round_trip' : 'one_way',
        'adults': params.passengers,
        'seat_class': params.seatClass,
        if (params.isFlexible) ...{
          'months': months.join(','),
          'trip_duration_days': params.flexibleTripDurationDays,
          'weekends_only': params.flexibleWeekendsOnly,
        } else ...{
          'departure_date': isoDay(params.departureDate),
          if (params.returnDate != null)
            'return_date': isoDay(params.returnDate!),
        },
      },
      // The server asks for every day of the months.
      options: params.isFlexible
          ? Options(receiveTimeout: const Duration(seconds: 150))
          : null,
    );
    return (
      flights: rowsOf(answer.data, 'flights')
          .where(_canBeShown)
          .map(FlightModel.fromJson)
          .toList(),
      isPartial: warningsOf(answer.data).isNotEmpty,
    );
  }

  static bool _canBeShown(Map<String, dynamic> flight) {
    String text(String key) => '${flight[key] ?? ''}'.trim();
    final price = double.tryParse(text('economy_price'));
    return text('origin_code').isNotEmpty &&
        text('destination_code').isNotEmpty &&
        DateTime.tryParse(text('departure_time')) != null &&
        DateTime.tryParse(text('arrival_time')) != null &&
        price != null &&
        price.isFinite &&
        price >= 0;
  }

  /// Airports by code, name or city; the usual ones for an empty [query].
  Future<List<AirportOption>> airports(String query) async =>
      (await const AirportsRepository().find(query)).airports;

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
