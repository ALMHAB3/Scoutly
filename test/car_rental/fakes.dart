import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/car_rental/data/cars_repository.dart';
import 'package:scoutly/models/car_model.dart';

CarModel car(
  String id, {
  String brand = 'BMW',
  String model = 'X5',
  String category = 'suv',
  double price = 85,
  String transmission = 'automatic',
  bool gps = false,
  List<String> features = const [],
  double rating = 4.8,
  String description = '',
  String city = 'Tripoli',
  double? lat,
  double? lng,
  String? partner,
  String? kind,
  int available = 1,
}) =>
    CarModel(
      id: id,
      brand: brand,
      model: model,
      category: category,
      vehicleType: kind,
      year: 2025,
      pricePerDay: price,
      seats: 4,
      transmission: transmission,
      fuelType: 'gasoline',
      features: features,
      rating: rating,
      pickupLocation: 'Tripoli',
      hasGPS: gps,
      description: description,
      city: city,
      latitude: lat,
      longitude: lng,
      partnerName: partner,
      partnerListingId: 12,
      availableVehicles: available,
    );

class FakeCarsRepository implements CarsRepository {
  final calls = <String>[];

  /// Null means no supported city is near the customer.
  CarPlace? home =
      const CarPlace(city: 'Tripoli', latitude: 32.9, longitude: 13.2);
  CurrentLocationError? locationError;
  Future<List<CarModel>> Function(CarPlace place) onNear =
      (place) async => [car('of ${place.city}')];

  @override
  Future<bool> canLocate() async => locationError == null;

  @override
  Future<CarPlace?> customerPlace() async {
    calls.add('place');
    final error = locationError;
    if (error != null) throw CurrentLocationException(error);
    return home;
  }

  @override
  Future<List<CarModel>> near(CarPlace place) {
    calls.add('near ${place.city} ${place.latitude}');
    return onNear(place);
  }
}
