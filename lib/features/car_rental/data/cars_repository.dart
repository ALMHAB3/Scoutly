import '../../../core/data/partner_inventory_repository.dart';
import '../../../core/services/current_location_service.dart';
import '../../../core/utils/geo_distance.dart';
import '../../../models/car_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/libyan_cities.dart';

/// The city whose cars are shown (the customer's own, or one they searched
/// for) and the customer's position when known.
class CarPlace {
  const CarPlace({required this.city, this.latitude, this.longitude});

  final String city;
  final double? latitude;
  final double? longitude;
}

/// Cars that partners offer.
class CarsRepository {
  const CarsRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

  /// Whether the phone would tell where it is, without asking the customer.
  Future<bool> canLocate() => _location.isAllowed();

  /// The city the customer is in or, while that has no cars, the closest one
  /// with an airport. Null when none is near. Throws a
  /// [CurrentLocationException] when the phone does not tell where it is.
  Future<CarPlace?> customerPlace() async {
    final place = await _location.getCurrentPlace();
    final position = place.position;
    CarPlace at(String city) => CarPlace(
          city: city,
          latitude: position.latitude,
          longitude: position.longitude,
        );
    final large = AirportOption.byCity(place.city ?? '')?.city ??
        AirportOption.nearestTo(position.latitude, position.longitude)?.city;
    if (large == null) return null;
    final own = libyanCityNear(position.latitude, position.longitude)?.name;
    return own != null && own != large && await _hasCars(at(own))
        ? at(own)
        : at(large);
  }

  Future<bool> _hasCars(CarPlace place) async {
    try {
      return (await near(place)).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// The cars of the city of [place] that can be rented, nearest first.
  Future<List<CarModel>> near(CarPlace place) async {
    final rows =
        await const PartnerInventoryRepository().of('car', city: place.city);
    final cars = rows.map(CarModel.fromJson);
    return carsOfCity(cars.where((car) => car.availableVehicles > 0), place);
  }
}

/// Only cars listed in the city of [place] (never other cities), with their
/// distance from the customer; nearest first, then best rated.
List<CarModel> carsOfCity(Iterable<CarModel> cars, CarPlace place) {
  final city = place.city.trim().toLowerCase();
  final inCity = <CarModel>[];
  for (final car in cars) {
    final carCity =
        (car.city.isNotEmpty ? car.city : car.pickupLocation).trim();
    if (carCity.toLowerCase() != city) continue;
    if (car.vehicleType == 'rental_office') continue;
    final distance = distanceMeters(
      fromLatitude: place.latitude,
      fromLongitude: place.longitude,
      toLatitude: car.latitude,
      toLongitude: car.longitude,
    );
    inCity.add(distance == null ? car : car.withDistanceMeters(distance));
  }
  return inCity
    ..sort((a, b) {
      final da = a.distanceMeters, db = b.distanceMeters;
      if (da != null && db != null && da != db) return da.compareTo(db);
      if (da != null && db == null) return -1;
      if (da == null && db != null) return 1;
      final byRating = b.rating.compareTo(a.rating);
      return byRating != 0 ? byRating : a.pricePerDay.compareTo(b.pricePerDay);
    });
}
