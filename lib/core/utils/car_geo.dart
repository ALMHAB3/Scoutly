import 'package:flutter/foundation.dart';

import '../../models/car_model.dart';
import 'geo_distance.dart';

List<CarModel> carsWithinRadius({
  required Iterable<CarModel> cars,
  required double latitude,
  required double longitude,
  required double radiusMeters,
}) {
  if (!validCoordinates(latitude, longitude) ||
      !radiusMeters.isFinite ||
      radiusMeters <= 0) {
    throw ArgumentError('A valid location and positive radius are required.');
  }
  final nearby = <CarModel>[];
  for (final car in cars) {
    final distance = distanceMeters(
      fromLatitude: latitude,
      fromLongitude: longitude,
      toLatitude: car.latitude,
      toLongitude: car.longitude,
    );
    if (distance == null) {
      debugPrint(
        'Car ${car.id} has no valid pickup coordinates and is excluded from nearby search.',
      );
    } else if (distance <= radiusMeters) {
      nearby.add(car.withDistanceMeters(distance));
    }
  }
  nearby.sort(
    (first, second) => first.distanceMeters!.compareTo(second.distanceMeters!),
  );
  return nearby;
}
