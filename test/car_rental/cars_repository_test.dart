import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/car_rental/data/car_text_search.dart';
import 'package:scoutly/features/car_rental/data/cars_repository.dart';
import 'package:scoutly/models/car_search.dart';

import 'fakes.dart';

void main() {
  test('finds cities in Arabic and English', () {
    expect(carCitiesMatching('بنغ'), ['Benghazi']);
    expect(carCitiesMatching('مصراته'), ['Misrata']);
    expect(carCitiesMatching('tri'), ['Tripoli']);
    expect(carCitiesMatching('الكفره'), ['Kufra']);
    expect(carCitiesMatching('x'), isEmpty);
    expect(carCitiesMatching('Cairo'), isEmpty);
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
