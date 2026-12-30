import 'package:geolocator/geolocator.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/core/services/price_comparison.dart';
import 'package:scoutly/features/hotel_booking/data/hotels_repository.dart';
import 'package:scoutly/models/exchange_rates.dart';
import 'package:scoutly/models/hotel_destination_suggestion.dart';
import 'package:scoutly/models/hotel_model.dart';
import 'package:scoutly/models/hotel_search.dart';
import 'package:scoutly/models/review_model.dart';

HotelModel hotel(String id, [Map<String, Object?> more = const {}]) =>
    HotelModel.fromJson({
      'id': id,
      'name': 'Hotel $id',
      'city': 'Tripoli',
      'source': 'partner',
      'price_per_night': 100,
      'price_currency': 'USD',
      'availability_known': true,
      'available_rooms': 4,
      ...more,
    });

HotelSearchParams stay({int rooms = 1, String city = 'Tripoli'}) =>
    HotelSearchParams(
      city: city,
      checkIn: DateTime(2027, 5, 1),
      checkOut: DateTime(2027, 5, 4),
      rooms: rooms,
    );

/// One euro is two dollars.
PriceComparison comparison({Future<ExchangeRates> Function()? load}) =>
    PriceComparison(
      clock: () => DateTime.utc(2026, 11, 1, 12),
      loadRates: load ?? () async => rates(),
    );

ExchangeRates rates() => ExchangeRates(
      fetchedAt: DateTime.utc(2026, 11, 1, 12),
      rates: {'EUR': ExchangeRate(0.5, DateTime.utc(2026, 11, 1, 12))},
    );

HotelDestinationSuggestion destination(String name, {String? localizedName}) =>
    HotelDestinationSuggestion(
      name: name,
      localizedName: localizedName,
      countryName: 'Libya',
      countryNameLocalized: 'ليبيا',
      latitude: 32.9,
      longitude: 13.2,
    );

class FakeHotelsRepository implements HotelsRepository {
  final calls = <String>[];

  Future<HotelAnswer> Function(HotelSearchParams params) onSearch =
      (_) async => answer([hotel('1')]);
  Future<List<HotelModel>> Function() onNear = () async => [hotel('near')];
  Future<List<HotelDestinationSuggestion>> Function(String query)
      onDestinations = (_) async => [destination('Tripoli')];
  ApiResult<List<ReviewModel>> onReviews = ApiResult.success(const []);
  CurrentLocationError? locationError;
  String? hereCity = 'Misrata';

  /// The bounds of the last search.
  (double?, double?)? prices;

  static HotelAnswer answer(List<HotelModel> hotels,
          {List<String> warnings = const [], bool failed = false}) =>
      (hotels: hotels, warnings: warnings, failed: failed);

  @override
  Future<HotelAnswer> search(
    HotelSearchParams params, {
    required String currency,
    double? priceMin,
    double? priceMax,
  }) {
    calls.add('search ${params.city} $currency');
    prices = (priceMin, priceMax);
    return onSearch(params);
  }

  @override
  Future<List<HotelModel>> near(double latitude, double longitude) {
    calls.add('near $latitude $longitude');
    return onNear();
  }

  @override
  Future<List<HotelDestinationSuggestion>> destinations(
    String query, {
    required String language,
    Future<void>? unneeded,
  }) {
    calls.add('destinations $query $language');
    unneeded?.then((_) => calls.add('unneeded $query'));
    return onDestinations(query);
  }

  @override
  Future<CurrentPlace> currentPlace() async {
    calls.add('place');
    if (locationError case final error?) throw CurrentLocationException(error);
    return CurrentPlace(
      position: Position(
        latitude: 32.325,
        longitude: 15.061,
        timestamp: DateTime(2027),
        accuracy: 1,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
      city: hereCity,
    );
  }

  @override
  Future<void> rememberCity(String city) async => calls.add('remember $city');

  @override
  Future<ApiResult<List<ReviewModel>>> reviews(String hotelId) async {
    calls.add('reviews $hotelId');
    return onReviews;
  }
}
