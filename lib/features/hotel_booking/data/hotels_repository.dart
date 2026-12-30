import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/partner_inventory_repository.dart';
import '../../../core/data/reviews_repository.dart';
import '../../../core/services/api_result.dart';
import '../../../core/services/current_location_service.dart';
import '../../../core/utils/hotel_geo.dart';
import '../../../core/utils/iso_day.dart';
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

  static const _nearbyMeters = 50000.0;

  /// The prices are in [currency].
  Future<HotelAnswer> search(
    HotelSearchParams params, {
    required String currency,
    double? priceMin,
    double? priceMax,
  }) async {
    final code = currency.trim().toUpperCase();
    if (!const {'USD', 'EUR', 'GBP', 'LYD'}.contains(code)) {
      throw ArgumentError.value(
          currency, 'currency', 'Only USD, EUR, GBP, and LYD are supported');
    }
    final destination = params.destinationCode?.trim() ?? '';
    final country = params.countryCode?.trim() ?? '';
    final place = params.placeId?.trim() ?? '';
    final hasPoint = params.latitude != null && params.longitude != null;
    final answer = await ApiClient.instance.http.get(
      '/hotels/search',
      queryParameters: {
        'city': params.city,
        if (destination.isNotEmpty) 'destination_code': destination,
        if (country.isNotEmpty) 'country_code': country.toUpperCase(),
        if (place.isNotEmpty) 'place_id': place,
        if (hasPoint) 'lat': params.latitude,
        if (hasPoint) 'lon': params.longitude,
        'check_in': isoDay(params.checkIn),
        'check_out': isoDay(params.checkOut),
        'rooms': params.rooms,
        'guests': params.guests,
        'currency': code,
        if (priceMin != null) 'price_min': priceMin,
        if (priceMax != null) 'price_max': priceMax,
      },
    );
    final hotels = <String, HotelModel>{};
    for (final row in rowsOf(answer.data, 'hotels')) {
      final hotel = HotelModel.fromJson(row);
      if (hotel.id.isNotEmpty) hotels.putIfAbsent(hotel.id, () => hotel);
    }
    final data = answer.data as Map;
    final status = '${data['status']}'.trim();
    return (
      hotels: hotels.values.toList(growable: false),
      warnings: warningsOf(data),
      failed: status == 'error' || status == 'unavailable',
    );
  }

  /// The hotels around a point, nearest first. Those of the partners stand
  /// in when the search does not answer.
  Future<List<HotelModel>> near(double latitude, double longitude) async {
    List<Map<String, dynamic>> rows;
    try {
      final answer = await ApiClient.instance.http.get(
        '/hotels/nearby',
        queryParameters: {
          'lat': latitude,
          'lon': longitude,
          'lng': longitude,
          'radius': _nearbyMeters,
        },
      );
      rows = rowsOf(answer.data, 'hotels');
    } on DioException catch (error) {
      debugPrint('Nearby hotel search unavailable, using partner inventory: '
          '${error.message}');
      rows = await const PartnerInventoryRepository().of('hotel');
    }
    return hotelsWithinRadius(
      hotels: rows.map(HotelModel.fromJson).toList(),
      latitude: latitude,
      longitude: longitude,
      radiusMeters: _nearbyMeters,
    );
  }

  /// Places whose name starts with [query]. The request is given up when
  /// [unneeded] completes.
  Future<List<HotelDestinationSuggestion>> destinations(
    String query, {
    required String language,
    Future<void>? unneeded,
  }) async {
    final stop = CancelToken();
    unawaited(unneeded?.then((_) => stop.cancel('Not needed any more')));
    final text = query.trim();
    if (text.length < 2) return const [];
    final answer = await ApiClient.instance.http.get(
      '/hotels/destinations/suggest',
      queryParameters: {
        'q': text,
        'language': language.toLowerCase().startsWith('ar') ? 'ar' : 'en',
      },
      cancelToken: stop,
    );
    final places = <HotelDestinationSuggestion>[];
    for (final row in rowsOf(answer.data, 'suggestions')) {
      try {
        places.add(HotelDestinationSuggestion.fromJson(row));
      } on FormatException {
        continue;
      }
    }
    return places;
  }

  /// Where the customer is. Throws a [CurrentLocationException] when the
  /// phone does not tell.
  Future<CurrentPlace> currentPlace() => _location.getCurrentPlace();

  /// Offered when the next search is opened.
  Future<void> rememberCity(String city) => HotelSearchHistory.saveCity(city);

  Future<ApiResult<List<ReviewModel>>> reviews(String hotelId) =>
      const ReviewsRepository().of(hotelId);
}
