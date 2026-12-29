import 'package:flutter/foundation.dart';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/announcement_model.dart';
import '../../../models/attraction_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/travel_package_model.dart';
import '../../attractions/logic/attractions_controller.dart';

/// What the home page shows, and the airports its flight search offers.
class HomeRepository {
  const HomeRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

  static ApiService get _api => ApiService.instance;

  Future<ApiResult<List<TravelPackage>>> offers() => _api.getOffers();

  Future<ApiResult<List<Announcement>>> announcements() =>
      _api.getAnnouncements();

  /// Landmarks from all Libyan cities; fails without a connection.
  Future<List<AttractionModel>> monuments() =>
      AttractionsController.loadFeaturedMonuments();

  /// Airports by code, name or city, all for an empty [query]; fails without
  /// a connection.
  Future<AirportSearchResult> findAirports(String query) =>
      _api.searchAirportDirectory(query);

  /// The airport closest to the phone. Null when the phone does not tell
  /// where it is, or when no airport is known around it.
  Future<AirportOption?> nearestAirport() async {
    try {
      final position = await _location.getPosition();
      return AirportOption.nearestTo(position.latitude, position.longitude);
    } on CurrentLocationException catch (error) {
      debugPrint('Home origin left as default: ${error.reason}');
      return null;
    }
  }

  /// The full address of a picture that may be stored on our server.
  String pictureUrl(String address) => ApiService.absoluteUrl(address);
}
