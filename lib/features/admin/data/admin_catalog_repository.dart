import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/attraction_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/travel_package_model.dart';

/// Offers and monuments the administrator publishes. Saving without an id
/// adds an entry.
class AdminCatalogRepository {
  const AdminCatalogRepository();

  ApiService get _api => ApiService.instance;

  Future<ApiResult<List<TravelPackage>>> offers() => _api.getAdminOffers();

  Future<ApiResult<void>> saveOffer(TravelPackage offer, {String? id}) =>
      _api.saveAdminOffer(offer, id: id);

  Future<ApiResult<void>> deleteOffer(String id) => _api.deleteAdminOffer(id);

  /// Flights of the airline partners, to link to an offer.
  Future<ApiResult<List<FlightModel>>> flights() =>
      _api.getAdminFlightListings();

  Future<ApiResult<List<AttractionModel>>> monuments() =>
      _api.getAdminMonuments();

  Future<ApiResult<void>> saveMonument(AttractionModel monument,
          {String? id}) =>
      _api.saveAdminMonument(monument, id: id);

  Future<ApiResult<void>> deleteMonument(String id) =>
      _api.deleteAdminMonument(id);

  /// Suggested programs for Libyan cities. The hotel price is a round starting
  /// figure, not a quote: the admin reviews it, and picks the flight, in the
  /// offer editor before anything is published.
  Future<List<TravelPackage>> templates() async {
    final raw = await rootBundle.loadString('assets/data/offer_templates.json');
    return (jsonDecode(raw) as List)
        .map((item) => TravelPackage.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}
