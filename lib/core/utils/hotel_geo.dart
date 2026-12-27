import 'package:flutter/foundation.dart';

import '../../models/hotel_model.dart';
import 'geo_distance.dart';

List<HotelModel> hotelsWithinRadius({
  required Iterable<HotelModel> hotels,
  required double latitude,
  required double longitude,
  required double radiusMeters,
}) {
  if (!validCoordinates(latitude, longitude) ||
      !radiusMeters.isFinite ||
      radiusMeters <= 0) {
    throw ArgumentError('A valid location and positive radius are required.');
  }

  final nearby = <HotelModel>[];
  for (final hotel in hotels) {
    final distance = distanceMeters(
      fromLatitude: latitude,
      fromLongitude: longitude,
      toLatitude: hotel.latitude,
      toLongitude: hotel.longitude,
    );
    if (distance == null) {
      debugPrint(
        'Hotel ${hotel.id} has no valid coordinates and is excluded from nearby search.',
      );
    } else if (distance <= radiusMeters) {
      nearby.add(hotel.withDistanceMeters(distance));
    }
  }
  nearby.sort(
    (first, second) => first.distanceMeters!.compareTo(second.distanceMeters!),
  );
  return nearby;
}
