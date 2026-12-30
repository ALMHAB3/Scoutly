import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/car_rental/view_models/car_filters_view_model.dart';
import 'package:scoutly/models/car_search.dart';

import 'fakes.dart';

void main() {
  final params = CarSearchParams(
    city: 'Tripoli',
    pickupDate: DateTime(2027, 5, 1, 10),
    returnDate: DateTime(2027, 5, 4, 10),
  );
  final cars = [
    car('1', gps: true, price: 85.5),
    car('2', category: 'economy', price: 30.2, transmission: 'manual'),
  ];

  CarFiltersViewModel open({CarFilters filters = const CarFilters()}) {
    final viewModel =
        CarFiltersViewModel(params: params, filters: filters, cars: cars);
    addTearDown(viewModel.dispose);
    return viewModel;
  }

  test('counts the cars that match', () {
    final viewModel = open();
    expect(viewModel.matches, 2);
    viewModel.setCarType('suv');
    expect(viewModel.matches, 1);
    viewModel.toggleFeature(CarFeature.gps);
    expect(viewModel.matches, 1);
    viewModel.setCarType('economy');
    expect(viewModel.matches, 0);
    viewModel.toggleFeature(CarFeature.gps);
    expect(viewModel.matches, 1);
  });

  test('starts with the filters in use and forgets them on request', () {
    final viewModel = open(
        filters: const CarFilters(
            carType: 'suv', maxPricePerDay: 90, features: {CarFeature.gps}));
    expect(viewModel.matches, 1);

    viewModel.reset();
    expect(viewModel.matches, 2);
    expect(viewModel.filters.carType, 'all');
    expect(viewModel.filters.features, isEmpty);
    expect(viewModel.filters.maxPricePerDay, isNull);
  });

  test('a price at the end of the range is no limit', () {
    final viewModel = open();
    expect((viewModel.lowest, viewModel.highest), (30, 86));

    viewModel.setPrices(30, 50);
    expect(viewModel.filters.minPricePerDay, isNull);
    expect(viewModel.filters.maxPricePerDay, 50);
    expect((viewModel.from, viewModel.to), (30, 50));
    expect(viewModel.matches, 1);

    viewModel.setPrices(31, 86);
    expect(viewModel.filters.minPricePerDay, 31);
    expect(viewModel.filters.maxPricePerDay, isNull);
  });

  test('a price kept from another city stays inside the range', () {
    final viewModel = open(
        filters: const CarFilters(minPricePerDay: 10, maxPricePerDay: 500));
    expect((viewModel.from, viewModel.to), (30, 86));
  });

  test('without cars there is no price range', () {
    final viewModel = CarFiltersViewModel(
        params: params, filters: const CarFilters(), cars: const []);
    addTearDown(viewModel.dispose);
    expect((viewModel.lowest, viewModel.highest), (0, 0));
    expect(viewModel.matches, 0);
  });

  test('the return moves behind a later pickup, and cannot come before it', () {
    final viewModel = open();
    viewModel.setPickup(DateTime(2027, 5, 3, 12));
    expect(viewModel.params.returnDate, DateTime(2027, 5, 4, 10));

    viewModel.setPickup(DateTime(2027, 5, 9, 12, 30));
    expect(viewModel.params.returnDate, DateTime(2027, 5, 10, 12, 30));

    expect(viewModel.setReturn(DateTime(2027, 5, 9, 12, 30)), isFalse);
    expect(viewModel.params.returnDate, DateTime(2027, 5, 10, 12, 30));
    expect(viewModel.setReturn(DateTime(2027, 5, 9, 18)), isTrue);
    expect(viewModel.params.returnDate, DateTime(2027, 5, 9, 18));
  });
}
