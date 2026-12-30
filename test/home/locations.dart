import 'package:geolocator/geolocator.dart';
import 'package:scoutly/core/services/current_location_service.dart';

/// A phone that does not tell where it is.
class NoLocation extends CurrentLocationService {
  const NoLocation();

  @override
  Future<Position> getPosition() async => throw const CurrentLocationException(
      CurrentLocationError.permissionDenied);
}

/// A phone in the middle of Tripoli.
class InTripoli extends CurrentLocationService {
  const InTripoli();

  @override
  Future<Position> getPosition() async => Position(
        latitude: 32.8872,
        longitude: 13.1913,
        timestamp: DateTime(2026),
        accuracy: 1,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
}
