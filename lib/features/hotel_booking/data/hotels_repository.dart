import 'dart:async';

import 'package:dio/dio.dart';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/hotel_destination_suggestion.dart';
import '../../../models/hotel_model.dart';
import '../../../models/hotel_search.dart';
import '../../../models/review_model.dart';
import 'hotel_search_history.dart';

/// What a search found. It [failed] when none of the providers answered.
typedef HotelAnswer = ({
  List<HotelModel> hotels,
  List<String> warnings,
  bool failed,
});

/// Hotels from the server, and the last search kept on the phone. What reads
/// lists from the server throws without a connection.
class HotelsRepository {
  const HotelsRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

  static ApiService get _api => ApiService.instance;

  static const _nearbyMeters = 50000.0;

  /// The prices are in [currency].
  Future<HotelAnswer> search(
    HotelSearchParams params, {
    required String currency,
    double? priceMin,
    double? priceMax,
  }) async {
    var warnings = const <String>[];
    var failed = false;
    final hotels = await _api.searchHotels(
      city: params.city,
      destinationCode: params.destinationCode,
      countryCode: params.countryCode,
      placeId: params.placeId,
      latitude: params.latitude,
      longitude: params.longitude,
      checkIn: params.checkIn,
      checkOut: params.checkOut,
      rooms: params.rooms,
      guests: params.guests,
      currency: currency,
      priceMin: priceMin,
      priceMax: priceMax,
      onWarnings: (found) => warnings = List.unmodifiable(found),
      onStatus: (status, _) =>
          failed = status == 'error' || status == 'unavailable',
    );
    return (hotels: hotels, warnings: warnings, failed: failed);
  }

  Future<List<HotelModel>> near(double latitude, double longitude) => _api
      .nearbyHotels(lat: latitude, lng: longitude, radiusMeters: _nearbyMeters);

  /// Places whose name starts with [query]. The request is given up when
  /// [unneeded] completes.
  Future<List<HotelDestinationSuggestion>> destinations(
    String query, {
    required String language,
    Future<void>? unneeded,
  }) {
    final token = CancelToken();
    unawaited(unneeded?.then((_) => token.cancel('Not needed any more')));
    return _api.suggestHotelDestinations(query,
        languageCode: language, cancelToken: token);
  }

  /// Where the customer is. Throws a [CurrentLocationException] when the
  /// phone does not tell.
  Future<CurrentPlace> currentPlace() => _location.getCurrentPlace();

  /// Offered when the next search is opened.
  Future<void> rememberCity(String city) => HotelSearchHistory.saveCity(city);

  Future<ApiResult<List<ReviewModel>>> reviews(String hotelId) =>
      _api.getReviews(itemId: hotelId);
}
