import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/airports_repository.dart';
import '../../../core/data/landmarks_repository.dart';
import '../../../core/data/partner_inventory_repository.dart';
import '../../../core/services/api_result.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/announcement_model.dart';
import '../../../models/attraction_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/travel_package_model.dart';

/// What the home page shows, and the airports its flight search offers.
class HomeRepository {
  const HomeRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

  static ApiClient get _api => ApiClient.instance;

  /// The offers of the partners, then those of Scoutly.
  Future<ApiResult<List<TravelPackage>>> offers() => _api.request((http) async {
        final partners =
            await const PartnerInventoryRepository().tryOf('package');
        final own = rowsOf((await http.get('/offers')).data, 'offers');
        return [...partners, ...own].map(TravelPackage.fromJson).toList();
      });

  Future<ApiResult<List<Announcement>>> announcements() =>
      _api.list('/announcements', 'announcements', Announcement.fromJson);

  /// Landmarks from all Libyan cities; fails without a connection.
  Future<List<AttractionModel>> monuments() =>
      const LandmarksRepository().featured(limit: 20);

  /// Airports by code, name or city, all for an empty [query]; fails without
  /// a connection.
  Future<AirportSearchResult> findAirports(String query) =>
      const AirportsRepository().find(query);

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
  String pictureUrl(String address) => ApiClient.absoluteUrl(address);
}
