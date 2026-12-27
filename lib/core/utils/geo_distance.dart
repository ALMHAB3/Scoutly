import 'dart:math' as math;

/// Distance over the ground, or null when either point is missing or invalid.
double? distanceMeters({
  required double? fromLatitude,
  required double? fromLongitude,
  required double? toLatitude,
  required double? toLongitude,
}) {
  if (!validCoordinates(fromLatitude, fromLongitude) ||
      !validCoordinates(toLatitude, toLongitude)) {
    return null;
  }
  const earthRadiusMeters = 6371000.0;
  double radians(double degrees) => degrees * math.pi / 180;
  final latitudeDelta = radians(toLatitude! - fromLatitude!);
  final longitudeDelta = radians(toLongitude! - fromLongitude!);
  final latitudeSine = math.sin(latitudeDelta / 2);
  final longitudeSine = math.sin(longitudeDelta / 2);
  final a = latitudeSine * latitudeSine +
      math.cos(radians(fromLatitude)) *
          math.cos(radians(toLatitude)) *
          longitudeSine *
          longitudeSine;
  final boundedA = a.clamp(0.0, 1.0);
  return earthRadiusMeters *
      2 *
      math.atan2(math.sqrt(boundedA), math.sqrt(1 - boundedA));
}

bool validCoordinates(double? latitude, double? longitude) =>
    latitude != null &&
    longitude != null &&
    latitude.isFinite &&
    longitude.isFinite &&
    latitude >= -90 &&
    latitude <= 90 &&
    longitude >= -180 &&
    longitude <= 180 &&
    !(latitude == 0 && longitude == 0);
