import 'libyan_cities.dart';

class HotelDestinationSuggestion {
  final String name;
  final String? localizedName;
  final String? countryName;
  final String? countryNameLocalized;
  final String? countryCode;
  final String? placeId;
  final String? destinationCode;
  final String type;
  final double? latitude;
  final double? longitude;

  const HotelDestinationSuggestion({
    required this.name,
    this.localizedName,
    this.countryName,
    this.countryNameLocalized,
    this.countryCode,
    this.placeId,
    this.destinationCode,
    this.type = 'city',
    this.latitude,
    this.longitude,
  });

  factory HotelDestinationSuggestion.fromJson(Map<String, dynamic> json) {
    double? coordinate(Object? value) {
      if (value is num && value.isFinite) return value.toDouble();
      return double.tryParse(value?.toString() ?? '');
    }

    String? optionalText(Object? value) {
      final text = value?.toString().trim();
      return text == null || text.isEmpty ? null : text;
    }

    final name = optionalText(json['name']) ??
        optionalText(json['name_en']) ??
        optionalText(json['city']) ??
        '';
    if (name.isEmpty) {
      throw const FormatException('Destination suggestion has no name');
    }

    return HotelDestinationSuggestion(
      name: name,
      localizedName:
          optionalText(json['localized_name']) ?? optionalText(json['name_ar']),
      countryName:
          optionalText(json['country_name']) ?? optionalText(json['country']),
      countryNameLocalized: optionalText(json['country_name_localized']) ??
          optionalText(json['country_name_ar']),
      countryCode: optionalText(json['country_code'])?.toUpperCase(),
      placeId: optionalText(json['place_id']),
      destinationCode:
          optionalText(json['destination_code']) ?? optionalText(json['code']),
      type: optionalText(json['type']) ?? 'city',
      latitude: coordinate(json['latitude'] ?? json['lat']),
      longitude: coordinate(json['longitude'] ?? json['lon']),
    );
  }

  String displayName(String languageCode) {
    if (languageCode.toLowerCase().startsWith('ar') &&
        localizedName?.isNotEmpty == true) {
      return localizedName!;
    }
    return name;
  }

  String displayCountry(String languageCode) {
    if (languageCode.toLowerCase().startsWith('ar') &&
        countryNameLocalized?.isNotEmpty == true) {
      return countryNameLocalized!;
    }
    return countryName ?? '';
  }

  /// The cities of Libya whose name fits what is typed, without the server.
  static List<HotelDestinationSuggestion> citiesMatching(String typed) => [
        for (final city in libyanCitiesMatching(typed))
          HotelDestinationSuggestion(
            name: city.name,
            localizedName: city.nameAr,
            countryName: 'Libya',
            countryNameLocalized: 'ليبيا',
            countryCode: 'LY',
            latitude: city.latitude,
            longitude: city.longitude,
          ),
      ];
}
