import 'package:flutter/material.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/home/data/home_repository.dart';
import 'package:scoutly/models/announcement_model.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/travel_package_model.dart';

TravelPackage offer(
  String id, {
  double price = 500,
  bool featured = false,
  String category = 'beach',
}) =>
    TravelPackage(
      id: id,
      title: id,
      location: 'Tripoli',
      country: 'Libya',
      description: '',
      imageUrl: '',
      pricePerPerson: price,
      flightPricePerPerson: 280,
      hotelPricePerNight: 107,
      durationNights: 5,
      rating: 0,
      reviewCount: 0,
      gradient: const LinearGradient(colors: [Colors.teal, Colors.blueGrey]),
      icon: Icons.location_city,
      highlights: const [],
      isFeatured: featured,
      category: category,
    );

AirportOption airport(String code, String city) => AirportOption(
    code: code, city: city, airportName: '$city Airport', country: 'Libya');

AirportSearchResult found(List<AirportOption> airports,
        {String type = 'search'}) =>
    AirportSearchResult(
      queryType: type,
      airports: airports,
      total: airports.length,
      hasMore: false,
    );

class FakeHomeRepository implements HomeRepository {
  ApiResult<List<TravelPackage>> storedOffers = ApiResult.success([]);
  ApiResult<List<Announcement>> storedAnnouncements = ApiResult.success([]);

  /// Null means the server refuses.
  List<AttractionModel>? storedMonuments = [];
  AirportOption? nearest;
  final calls = <String>[];

  /// Answers a search of airports.
  Future<AirportSearchResult> Function(String query) search =
      (_) async => found(const []);

  @override
  Future<ApiResult<List<TravelPackage>>> offers() async {
    calls.add('offers');
    return storedOffers;
  }

  @override
  Future<ApiResult<List<Announcement>>> announcements() async {
    calls.add('announcements');
    return storedAnnouncements;
  }

  @override
  Future<List<AttractionModel>> monuments() async {
    calls.add('monuments');
    return storedMonuments ?? (throw Exception('no connection'));
  }

  @override
  Future<AirportSearchResult> findAirports(String query) {
    calls.add('airports "$query"');
    return search(query);
  }

  @override
  Future<AirportOption?> nearestAirport() async {
    calls.add('nearest');
    return nearest;
  }

  @override
  String pictureUrl(String address) => 'https://server$address';
}
