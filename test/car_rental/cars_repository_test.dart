import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/car_rental/data/cars_repository.dart';
import 'package:scoutly/models/car_model.dart';
import 'package:scoutly/models/car_search.dart';

import 'fakes.dart';

/// A phone that stands at a place, and the cities that have cars.
class _Cars extends CarsRepository {
  _Cars(double latitude, double longitude, {this.cities = const []})
      : super(location: _Phone(latitude, longitude));

  final List<String> cities;
  bool isOffline = false;

  @override
  Future<List<CarModel>> near(CarPlace place) async => isOffline
      ? throw StateError('offline')
      : [if (cities.contains(place.city)) car('1', city: place.city)];
}

class _Phone extends CurrentLocationService {
  const _Phone(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  @override
  Future<CurrentPlace> getCurrentPlace() async => CurrentPlace(
        position: Position(
          latitude: latitude,
          longitude: longitude,
          timestamp: DateTime(2030),
          accuracy: 1,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
      );
}

void main() {
  group('the customer is shown', () {
    test('the cars of their own city', () async {
      final place = await _Cars(32.75, 12.72, cities: ['Zawiya', 'Tripoli'])
          .customerPlace();
      expect(place?.city, 'Zawiya');
      expect(place?.latitude, 32.75);
    });

    test('those of the closest large city while their own has none', () async {
      final cars = _Cars(32.75, 12.72, cities: ['Tripoli']);
      expect((await cars.customerPlace())?.city, 'Tripoli');
      cars.isOffline = true;
      expect((await cars.customerPlace())?.city, 'Tripoli');
    });

    test('none without a real place', () async {
      expect(await _Cars(0, 0).customerPlace(), isNull);
    });
  });

  test('customers only see cars of their city, nearest first', () {
    const customer =
        CarPlace(city: 'Tripoli', latitude: 32.8872, longitude: 13.1913);
    final cars = carsOfCity([
      car('far', lat: 32.80, lng: 13.25, rating: 5),
      car('near', lat: 32.888, lng: 13.19, rating: 3),
      car('no-pin', rating: 4.9),
      car('misrata', city: 'Misrata', lat: 32.37, lng: 15.09),
      car('benghazi', city: 'Benghazi'),
      car('office', kind: 'rental_office'),
    ], customer);
    expect(cars.map((c) => c.id), ['near', 'far', 'no-pin']);
    expect(cars.first.distanceMeters, lessThan(500));
    expect(cars[1].distanceMeters, greaterThan(9000));
  });

  test('filters combine car type, daily price and features', () {
    final cars = [
      car('1', gps: true, features: ['Bluetooth']),
      car('2', category: 'economy', price: 30, transmission: 'manual'),
      car('3', category: 'electric', price: 75, features: ['GPS navigation']),
      car('gone', available: 0),
    ];
    List<String> left(CarFilters filters) =>
        [for (final car in cars.where(filters.matches)) car.id];

    expect(left(const CarFilters()), ['1', '2', '3']);
    expect(left(const CarFilters(carType: 'suv')), ['1']);
    expect(
        left(const CarFilters(minPricePerDay: 40, maxPricePerDay: 80)), ['3']);
    expect(left(const CarFilters(features: {CarFeature.gps})), ['1', '3']);
    expect(
        left(const CarFilters(
            features: {CarFeature.automatic, CarFeature.bluetooth})),
        ['1']);
  });

  test('rental days count calendar days', () {
    final params = CarSearchParams(
      city: 'Tripoli',
      pickupDate: DateTime(2026, 12, 1, 10),
      returnDate: DateTime(2026, 12, 4, 18, 30),
    );
    // Charged by calendar days like the server, whatever the times.
    expect(params.days, 3);
    expect(params.copyWith(returnDate: DateTime(2026, 12, 1, 20)).days, 1);
    final initial = CarSearchParams.initial();
    expect(initial.pickupDate.hour, 10);
    expect(initial.days, 3);
  });
}
