import 'map_search_result.dart';

/// A place the customer saved.
class FavoritePlace {
  final String id;
  final String title;
  final String subtitle;
  final String
      type; // 'destination' | 'hotel' | 'attraction' | 'restaurant' | 'cafe'
  final String? imageUrl;
  final double? latitude;
  final double? longitude;

  const FavoritePlace({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.type,
    this.imageUrl,
    this.latitude,
    this.longitude,
  });

  factory FavoritePlace.fromMapSearchResult(MapSearchResult place) {
    final id = place.placeId ??
        '${place.category}:${place.title}:${place.address}'.toLowerCase();
    return FavoritePlace(
      id: id,
      title: place.title,
      subtitle: place.address,
      type: place.category,
      imageUrl: place.thumbnail,
      latitude: place.latitude,
      longitude: place.longitude,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'type': type,
        'image_url': imageUrl,
        'latitude': latitude,
        'longitude': longitude,
      };

  factory FavoritePlace.fromJson(Map<String, dynamic> j) => FavoritePlace(
        id: j['id'] as String,
        title: j['title'] as String,
        subtitle: (j['subtitle'] as String?) ?? '',
        type: j['type'] as String,
        imageUrl: j['image_url'] as String?,
        latitude: (j['latitude'] as num?)?.toDouble(),
        longitude: (j['longitude'] as num?)?.toDouble(),
      );
}
