import 'package:flutter/material.dart';
import '../core/constants/app_colors.dart';
import 'flight_model.dart';
import 'offer_stop.dart';

class TravelPackage {
  final String id;
  final String title;
  final String location;
  final String country;
  final String destinationCode;
  final String description;
  final String titleAr;
  final String locationAr;
  final String countryAr;
  final String descriptionAr;
  final String imageUrl;
  final double pricePerPerson;

  /// The price before the discount, when the admin set one.
  final double? originalPricePerPerson;
  final double flightPricePerPerson;
  final double hotelPricePerNight;
  final int durationNights;
  final double rating;
  final int reviewCount;
  final LinearGradient gradient;
  final IconData icon;
  final List<String> highlights;
  final List<String> highlightsAr;
  final bool isFeatured;
  final String badge;
  final String
      category; // 'beach' | 'city' | 'mountain' | 'desert' | 'cultural'
  final int? partnerListingId;
  final int? flightListingId;
  final FlightModel? flight;

  /// Admin-made day plan (empty when the offer has none).
  final List<OfferStop> itinerary;

  /// Whether it is on the announcement board; only the administrator's list
  /// has it.
  final bool? announced;

  const TravelPackage({
    required this.id,
    required this.title,
    required this.location,
    required this.country,
    this.destinationCode = '',
    required this.description,
    this.titleAr = '',
    this.locationAr = '',
    this.countryAr = '',
    this.descriptionAr = '',
    required this.imageUrl,
    required this.pricePerPerson,
    this.originalPricePerPerson,
    required this.flightPricePerPerson,
    required this.hotelPricePerNight,
    required this.durationNights,
    required this.rating,
    required this.reviewCount,
    required this.gradient,
    required this.icon,
    required this.highlights,
    this.highlightsAr = const [],
    this.isFeatured = false,
    this.badge = '',
    this.category = 'city',
    this.partnerListingId,
    this.flightListingId,
    this.flight,
    this.itinerary = const [],
    this.announced,
  });

  /// The order offers are shown in.
  static int featuredThenCheaper(TravelPackage a, TravelPackage b) {
    if (a.isFeatured != b.isFeatured) return a.isFeatured ? -1 : 1;
    return a.pricePerPerson.compareTo(b.pricePerPerson);
  }

  String displayTitle(String languageCode) =>
      _localized(title, titleAr, languageCode);

  String displayLocation(String languageCode) =>
      _localized(location, locationAr, languageCode);

  String displayCountry(String languageCode) =>
      _localized(country, countryAr, languageCode);

  String displayDescription(String languageCode) =>
      _localized(description, descriptionAr, languageCode);

  List<String> displayHighlights(String languageCode) =>
      languageCode.toLowerCase().startsWith('ar') && highlightsAr.isNotEmpty
          ? highlightsAr
          : highlights;

  /// False for an offer with one price for everything, not split into flight
  /// and hotel.
  bool get hasPriceBreakdown =>
      flightPricePerPerson + hotelPricePerNight * durationNights > 0;

  static String _localized(
          String original, String localized, String languageCode) =>
      languageCode.toLowerCase().startsWith('ar') && localized.trim().isNotEmpty
          ? localized
          : original;

  /// إجمالي سعر العرض للشخص الواحد (تذكرة + إقامة الليالي كلها).
  double get totalPricePerPerson => hasPriceBreakdown
      ? flightPricePerPerson + (hotelPricePerNight * durationNights)
      : pricePerPerson;

  /// Only while the price before is really higher than what is paid now.
  bool get isDiscounted => (originalPricePerPerson ?? 0) > totalPricePerPerson;

  /// Never rounded up to a bigger discount than it is.
  int get discountPercent => isDiscounted
      ? ((originalPricePerPerson! - totalPricePerPerson) *
              100 /
              originalPricePerPerson!)
          .floor()
      : 0;

  /// أيقونة مناسبة حسب فئة العرض — بتتحسب تلقائيًا لو العرض جاي من API
  /// حقيقي (الداشبورد بيبعت category كنص بس، مش أيقونة Flutter).
  static IconData iconForCategory(String category) => switch (category) {
        'beach' => Icons.beach_access,
        'mountain' => Icons.terrain,
        'desert' => Icons.wb_sunny_outlined,
        'cultural' => Icons.temple_buddhist,
        _ => Icons.location_city,
      };

  factory TravelPackage.fromJson(Map<String, dynamic> json) {
    final category = (json['category'] ?? 'city').toString();
    final id = (json['id'] ?? '').toString();
    final rawFlight = json['flight'];
    final flight = rawFlight is Map
        ? FlightModel.fromJson(Map<String, dynamic>.from(rawFlight))
        : null;
    return TravelPackage(
      id: id,
      title: (json['title'] ?? '').toString(),
      location: (json['location'] ?? '').toString(),
      country: (json['country'] ?? '').toString(),
      destinationCode: (json['destination_code'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      titleAr: (json['title_ar'] ?? '').toString(),
      locationAr: (json['city_ar'] ?? json['location_ar'] ?? '').toString(),
      countryAr: (json['country_ar'] ?? '').toString(),
      descriptionAr: (json['description_ar'] ?? '').toString(),
      imageUrl: (json['image_url'] ?? '').toString(),
      pricePerPerson: _parseDouble(
          json['total_price_per_person'] ?? json['price_per_person']),
      originalPricePerPerson: json['original_price_per_person'] == null
          ? null
          : _parseDouble(json['original_price_per_person']),
      flightPricePerPerson: _parseDouble(
        json['flight_price_per_person'],
        flight?.economyPrice ?? 0,
      ),
      hotelPricePerNight: _parseDouble(json['hotel_price_per_night']),
      durationNights: _parseInt(json['duration_nights']),
      rating: _parseDouble(json['rating']),
      reviewCount: _parseInt(json['review_count']),
      // الداشبورد بيدير بيانات نصية بس (لون/تصنيف)، فالـ gradient بيتحدد
      // تلقائيًا من الـ id عشان كل عرض ياخد شكل ثابت ومختلف عن اللي جنبه.
      gradient: AppColors.destinationGradients[
          id.hashCode.abs() % AppColors.destinationGradients.length],
      icon: iconForCategory(category),
      highlights: (json['highlights'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      highlightsAr: (json['highlights_ar'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      isFeatured: json['is_featured'] == true ||
          const {'1', 'true'}
              .contains(json['is_featured']?.toString().toLowerCase()),
      badge: _badge((json['badge'] ?? '').toString()),
      category: category,
      partnerListingId: json['partner_listing_id'] == null
          ? null
          : _parseInt(json['partner_listing_id']),
      flightListingId: json['flight_listing_id'] == null
          ? null
          : _parseInt(json['flight_listing_id']),
      flight: flight,
      itinerary: OfferStop.sorted((json['itinerary'] as List? ?? const [])
          .whereType<Map>()
          .map((stop) => OfferStop.fromJson(Map<String, dynamic>.from(stop)))
          .where((stop) => stop.name.trim().isNotEmpty)),
      announced: json['announced'] as bool?,
    );
  }

  /// Offers imported earlier are still labelled as estimates in the database.
  static String _badge(String text) =>
      text.toLowerCase().contains('estimated') || text.contains('تقديري')
          ? ''
          : text;

  static int _parseInt(dynamic value, [int fallback = 0]) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) {
      return int.tryParse(value) ?? double.tryParse(value)?.toInt() ?? fallback;
    }
    return fallback;
  }

  static double _parseDouble(dynamic value, [double fallback = 0]) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? fallback;
    return fallback;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'title_ar': titleAr,
        'location': location,
        'city_ar': locationAr,
        'country': country,
        'country_ar': countryAr,
        'destination_code': destinationCode,
        'description': description,
        'description_ar': descriptionAr,
        'image_url': imageUrl,
        'price_per_person': pricePerPerson,
        'original_price_per_person': originalPricePerPerson,
        'flight_price_per_person': flightPricePerPerson,
        'hotel_price_per_night': hotelPricePerNight,
        'duration_nights': durationNights,
        'rating': rating,
        'review_count': reviewCount,
        'highlights': highlights,
        'highlights_ar': highlightsAr,
        'is_featured': isFeatured,
        'badge': badge,
        'category': category,
        'partner_listing_id': partnerListingId,
        'flight_listing_id': flightListingId,
        'itinerary': itinerary.map((stop) => stop.toJson()).toList(),
        if (announced != null) 'announced': announced,
      };
}
