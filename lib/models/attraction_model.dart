import '../core/utils/json_values.dart';
import 'libyan_cities.dart';

class AttractionModel {
  final String id;
  final String name;
  final String city;
  final String country;
  final String description;
  final String
      category; // 'landmark' | 'museum' | 'park' | 'beach' | 'restaurant' | 'shopping'
  final String categoryTag;
  final double rating;
  final int reviewCount;
  final int visitCount;
  final int countryVisitCount;
  final double? entryFee;
  final String? imageUrl;
  final double latitude;
  final double longitude;
  final String? openingHours;
  final List<String> tags;
  final double? distanceKm;
  final String? bestTimeToVisit;
  final int? partnerListingId;
  final String? partnerName;
  final String? sourceProvider;
  final String? sourceAttribution;

  /// Photographer and license, for photos that must be credited.
  final String? imageCredit;
  final String? imageLicenseUrl;
  final String? imageSourceUrl;
  final String? descriptionAr;
  final String? wikidataId;
  final String? wikipediaUrl;
  final String? nameEn;
  final String? nameAr;
  final String? cityAr;
  final String? countryAr;

  const AttractionModel({
    required this.id,
    required this.name,
    required this.city,
    required this.country,
    required this.description,
    required this.category,
    required this.rating,
    required this.reviewCount,
    this.visitCount = 0,
    this.countryVisitCount = 0,
    this.categoryTag = '',
    this.entryFee,
    this.imageUrl,
    required this.latitude,
    required this.longitude,
    this.openingHours,
    required this.tags,
    this.distanceKm,
    this.bestTimeToVisit,
    this.partnerListingId,
    this.partnerName,
    this.sourceProvider,
    this.sourceAttribution,
    this.imageCredit,
    this.imageLicenseUrl,
    this.imageSourceUrl,
    this.descriptionAr,
    this.wikidataId,
    this.wikipediaUrl,
    this.nameEn,
    this.nameAr,
    this.cityAr,
    this.countryAr,
  });

  bool get isFree => entryFee == null || entryFee == 0;

  String get title => name;
  String displayName(String languageCode) => localizedName(
        name,
        languageCode,
        arabicName: nameAr,
      );

  static String localizedName(
    String name,
    String languageCode, {
    String? arabicName,
  }) {
    if (!languageCode.toLowerCase().startsWith('ar')) return name;
    if (arabicName?.trim().isNotEmpty == true) return arabicName!.trim();
    return _arabicPlaceNames[name.trim().toLowerCase()] ?? name;
  }

  String displayDescription(String languageCode) =>
      languageCode.toLowerCase().startsWith('ar') &&
              descriptionAr?.trim().isNotEmpty == true
          ? descriptionAr!.trim()
          : description;

  String displayCity(String languageCode) {
    if (!languageCode.toLowerCase().startsWith('ar')) return city;
    if (cityAr?.trim().isNotEmpty == true) return cityAr!.trim();
    return _arabicCityNames[city.trim().toLowerCase()] ?? city;
  }

  String displayCountry(String languageCode) {
    if (!languageCode.toLowerCase().startsWith('ar')) return country;
    if (countryAr?.trim().isNotEmpty == true) return countryAr!.trim();
    return _arabicCountryNames[country.trim().toLowerCase()] ?? country;
  }

  String displayLocation(String languageCode) {
    final displayedCity = displayCity(languageCode);
    final displayedCountry = displayCountry(languageCode);
    final separator = languageCode.toLowerCase().startsWith('ar') ? '، ' : ', ';
    return [displayedCity, displayedCountry]
        .where((part) => part.trim().isNotEmpty)
        .join(separator);
  }

  String get location =>
      [city, country].where((part) => part.trim().isNotEmpty).join(', ');
  String get categoryLabel => categoryTag.isNotEmpty ? categoryTag : category;
  String get workingHours => openingHours ?? '';
  bool get isExternal => sourceProvider != null && sourceProvider!.isNotEmpty;

  /// Shops, restaurants and cafes are places too, but no landmarks.
  bool get isLandmark => const {
        'historical',
        'natural',
        'cultural',
        'architecture',
        'landmark',
        'market',
        'museum',
        'park',
        'beach',
      }.contains(category.toLowerCase());

  static const Map<String, String> _arabicPlaceNames = {
    'royal palace of tripoli': 'القصر الملكي في طرابلس',
    'libyan museum': 'المتحف الليبي',
    'royal miramare theatre': 'مسرح ميراماري الملكي',
    'red castle museum': 'متحف السرايا الحمراء',
    'the red castle': 'السرايا الحمراء',
    'marcus aurelius arch': 'قوس ماركوس أوريليوس',
    'arch of marcus aurelius': 'قوس ماركوس أوريليوس',
    'oea': 'أويا',
  };

  /// City name in the user's language (Arabic names for known cities).
  static String localizedCityName(String city, String languageCode) {
    if (!languageCode.toLowerCase().startsWith('ar')) return city;
    final name = city.trim().toLowerCase();
    return _arabicCityNames[name] ??
        libyanCities
            .where((known) => known.name.toLowerCase() == name)
            .firstOrNull
            ?.nameAr ??
        city;
  }

  static const Map<String, String> _arabicCityNames = {
    'tripoli': 'طرابلس',
    'misrata': 'مصراتة',
    'benghazi': 'بنغازي',
    'sebha': 'سبها',
    'cairo': 'القاهرة',
    'jeddah': 'جدة',
    'istanbul': 'إسطنبول',
    'bali': 'بالي',
    'dubai': 'دبي',
    'male': 'ماليه',
    'malé': 'ماليه',
    'tunis': 'تونس',
    'khoms': 'الخمس',
    'al bayda': 'البيضاء',
    'tobruk': 'طبرق',
    'ghat': 'غات',
    'kufra': 'الكفرة',
    'sirte': 'سرت',
    'ghadames': 'غدامس',
    'shahhat': 'شحات',
    'sabratha': 'صبراتة',
    'derna': 'درنة',
    'zliten': 'زليتن',
    'nalut': 'نالوت',
    'gharyan': 'غريان',
  };

  static const Map<String, String> _arabicCountryNames = {
    'libya': 'ليبيا',
    'egypt': 'مصر',
    'saudi arabia': 'السعودية',
    'turkey': 'تركيا',
    'turkiye': 'تركيا',
    'indonesia': 'إندونيسيا',
    'united arab emirates': 'الإمارات العربية المتحدة',
    'uae': 'الإمارات العربية المتحدة',
    'maldives': 'المالديف',
  };

  factory AttractionModel.fromJson(Map<String, dynamic> json) {
    final location =
        stringFromDynamic(json['location']).split('/').first.trim();
    final locationParts = location.split(',');
    final locationCity = locationParts.first.trim();
    final locationCountry =
        locationParts.length > 1 ? locationParts[1].trim() : '';
    final rawCity = stringFromDynamic(json['city']);
    final rawCountry = stringFromDynamic(json['country']);
    final city = (rawCity.isEmpty ? locationCity : rawCity)
        .split('/')
        .first
        .split(',')
        .first
        .trim();
    final country = (rawCountry.isEmpty ? locationCountry : rawCountry)
        .split('/')
        .first
        .trim();
    return AttractionModel(
      id: stringFromDynamic(json['id']),
      name: stringFromDynamic(json['name'], stringFromDynamic(json['title'])),
      city: city,
      country: country,
      description: stringFromDynamic(json['description']),
      category: stringFromDynamic(json['category']),
      rating: doubleFromDynamic(json['rating']),
      reviewCount: intFromDynamic(json['review_count']),
      visitCount: intFromDynamic(json['visit_count']),
      countryVisitCount: intFromDynamic(json['country_visit_count']),
      categoryTag: stringFromDynamic(json['category_tag']),
      entryFee: json['entry_fee'] == null
          ? null
          : doubleFromDynamic(json['entry_fee']),
      imageUrl: json['image_url'] == null
          ? null
          : stringFromDynamic(json['image_url']),
      latitude: doubleFromDynamic(json['latitude']),
      longitude: doubleFromDynamic(json['longitude']),
      openingHours: json['opening_hours'] == null &&
              json['working_hours'] == null
          ? null
          : stringFromDynamic(json['opening_hours'] ?? json['working_hours']),
      tags: (json['tags'] as List? ?? []).map((e) => e.toString()).toList(),
      distanceKm: json['distance_km'] == null
          ? null
          : doubleFromDynamic(json['distance_km']),
      bestTimeToVisit: json['best_time_to_visit'] == null
          ? null
          : stringFromDynamic(json['best_time_to_visit']),
      partnerListingId: json['partner_listing_id'] == null
          ? null
          : intFromDynamic(json['partner_listing_id']),
      partnerName: json['partner_name']?.toString(),
      sourceProvider: json['source_provider']?.toString(),
      sourceAttribution: json['source_attribution']?.toString(),
      imageCredit: json['image_credit']?.toString(),
      imageLicenseUrl: json['image_license_url']?.toString(),
      imageSourceUrl: json['image_source_url']?.toString(),
      descriptionAr: json['description_ar']?.toString(),
      wikidataId: json['wikidata_id']?.toString(),
      wikipediaUrl: json['wikipedia_url']?.toString(),
      nameEn: json['name_en']?.toString(),
      nameAr: json['name_ar']?.toString(),
      cityAr: json['city_ar']?.toString(),
      countryAr: json['country_ar']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': name,
        'location': location,
        'category_tag': categoryTag,
        'category': category,
        'rating': rating,
        'review_count': reviewCount,
        'description': description,
        'working_hours': openingHours ?? '',
        'best_time_to_visit': bestTimeToVisit ?? '',
        'entry_fee': entryFee,
        'image_url': imageUrl ?? '',
        'tags': tags,
        if (sourceProvider != null) 'source_provider': sourceProvider,
        if (sourceAttribution != null) 'source_attribution': sourceAttribution,
        if (imageCredit != null) 'image_credit': imageCredit,
        if (imageLicenseUrl != null) 'image_license_url': imageLicenseUrl,
        if (imageSourceUrl != null) 'image_source_url': imageSourceUrl,
        if (descriptionAr != null) 'description_ar': descriptionAr,
        if (wikidataId != null) 'wikidata_id': wikidataId,
        if (wikipediaUrl != null) 'wikipedia_url': wikipediaUrl,
        if (nameEn != null) 'name_en': nameEn,
        if (nameAr != null) 'name_ar': nameAr,
        if (cityAr != null) 'city_ar': cityAr,
        if (countryAr != null) 'country_ar': countryAr,
      };
}
