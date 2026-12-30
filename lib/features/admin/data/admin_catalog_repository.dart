import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../../../core/api/api_client.dart';
import '../../../core/services/api_result.dart';
import '../../../models/attraction_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/travel_package_model.dart';

/// Offers and monuments the administrator publishes. Saving without an id
/// adds an entry.
class AdminCatalogRepository {
  const AdminCatalogRepository();

  static ApiClient get _api => ApiClient.instance;

  Future<ApiResult<List<TravelPackage>>> offers() =>
      _api.list('/admin/offers', 'offers', TravelPackage.fromJson);

  Future<ApiResult<void>> saveOffer(TravelPackage offer, {String? id}) =>
      _api.save('/admin/offers', offer.toJson(), id: id);

  Future<ApiResult<void>> deleteOffer(String id) =>
      _api.send((http) => http.delete('/admin/offers/$id'));

  /// Flights of the airline partners, to link to an offer.
  Future<ApiResult<List<FlightModel>>> flights() =>
      _api.list('/admin/flight-listings', 'flights', FlightModel.fromJson);

  Future<ApiResult<List<AttractionModel>>> monuments() =>
      _api.list('/admin/monuments', 'monuments', AttractionModel.fromJson);

  Future<ApiResult<void>> saveMonument(AttractionModel monument,
          {String? id}) =>
      _api.save('/admin/monuments', monument.toJson(), id: id);

  Future<ApiResult<void>> deleteMonument(String id) =>
      _api.send((http) => http.delete('/admin/monuments/$id'));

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
