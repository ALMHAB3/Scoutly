import '../../../models/attraction_place_suggestion.dart';

/// What the customer looks for: the landmarks of a city or a country, around
/// a chosen place, or one landmark by name.
class AttractionSearch {
  const AttractionSearch({
    this.city = '',
    this.country,
    this.language = 'en',
    this.display = '',
    this.latitude,
    this.longitude,
    this.south,
    this.west,
    this.north,
    this.east,
    this.placeId,
    this.query,
  });

  /// The landmarks around a chosen [place].
  factory AttractionSearch.around(AttractionPlaceSuggestion place,
          {required String language}) =>
      AttractionSearch(
        city: place.isCountry
            ? ''
            : place.city.isNotEmpty
                ? place.city
                : place.label,
        country:
            place.countryCode.isNotEmpty ? place.countryCode : place.country,
        language: language,
        display: place.label,
        latitude: place.latitude,
        longitude: place.longitude,
        south: place.south,
        west: place.west,
        north: place.north,
        east: place.east,
        placeId: place.placeId,
        // The chosen landmark is listed first, then what is around it.
        query: place.isLandmark ? place.label : null,
      );

  final String city;
  final String? country;
  final String language;

  /// How the search field names it.
  final String display;
  final double? latitude;
  final double? longitude;
  final double? south;
  final double? west;
  final double? north;
  final double? east;
  final String? placeId;
  final String? query;
}
