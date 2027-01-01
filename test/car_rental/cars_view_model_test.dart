import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/car_rental/view_models/cars_view_model.dart';
import 'package:scoutly/models/car_model.dart';
import 'package:scoutly/models/car_search.dart';

import 'fakes.dart';

void main() {
  late FakeCarsRepository cars;
  late CarsViewModel viewModel;

  setUp(() {
    cars = FakeCarsRepository();
    viewModel = CarsViewModel(cars: cars);
  });
  tearDown(() => viewModel.dispose());

  List<String> shown() => [for (final car in viewModel.cars) car.id];

  test('shows the cars of the city the customer is in', () async {
    final locating = viewModel.locate();
    expect(viewModel.stage, CarsStage.locating);
    await locating;

    expect(viewModel.stage, CarsStage.cars);
    expect(viewModel.city, 'Tripoli');
    expect(viewModel.isHome, isTrue);
    expect(shown(), ['of Tripoli']);
    expect(cars.calls, ['place', 'near Tripoli 32.9']);
  });

  test('needs the position to show cars', () async {
    cars.locationError = CurrentLocationError.serviceDisabled;
    await viewModel.locate();
    expect(viewModel.stage, CarsStage.noPlace);
    expect(viewModel.locationError, CurrentLocationError.serviceDisabled);
    expect(viewModel.isFarFromCities, isFalse);

    cars
      ..locationError = null
      ..home = null;
    await viewModel.locate();
    expect(viewModel.stage, CarsStage.noPlace);
    expect(viewModel.locationError, isNull);
    expect(viewModel.isFarFromCities, isTrue);
  });

  test('says when the cars cannot be read, and tries again', () async {
    cars.onNear = (_) async => throw Exception('no connection');
    await viewModel.locate();
    expect(viewModel.stage, CarsStage.failed);

    cars.onNear = (_) async => [car('1')];
    await viewModel.reload();
    expect(viewModel.stage, CarsStage.cars);
    expect(cars.calls, ['place', 'near Tripoli 32.9', 'near Tripoli 32.9']);
  });

  group('the search field', () {
    List<String> offered() => [for (final city in viewModel.cities) city.name];

    test('filters the cars by name while typing', () async {
      cars.onNear =
          (_) async => [car('1'), car('2', brand: 'Toyota', model: 'Corolla')];
      await viewModel.locate();

      viewModel.search('تويوتا');
      expect(shown(), ['2']);
      viewModel.search('zzz');
      expect(viewModel.stage, CarsStage.noMatch);
      expect(viewModel.query, 'zzz');
      expect(cars.calls, hasLength(2));
    });

    test('offers cities, and a typed city is no failed search', () async {
      await viewModel.locate();
      viewModel.search('بنغ');

      expect(offered(), ['Benghazi']);
      expect(viewModel.stage, CarsStage.cityTyped);
      expect(viewModel.cityFor('بنغ'), 'Benghazi');
    });

    test('offers the cities of Libya from the first letter', () async {
      await viewModel.locate();
      viewModel.search('ط');
      expect(offered(), ['Tripoli', 'Tobruk']);
      viewModel.search('غد');
      expect(offered(), ['Ghadames']);
      viewModel.search('khum');
      expect(offered(), ['Khoms']);
      viewModel.search('Cairo');
      expect(offered(), isEmpty);
      viewModel.search(' ');
      expect(offered(), isEmpty);
    });

    test('keeps a name that finds cars and is a city too', () async {
      cars.onNear = (_) async => [car('1', partner: 'Misrata Cars')];
      await viewModel.locate();
      viewModel.search('misrata');

      expect(offered(), ['Misrata']);
      expect(viewModel.cityFor('misrata'), isNull);
    });

    test('opens another city, seen from where the customer is', () async {
      await viewModel.locate();
      viewModel.search('بنغ');
      await viewModel.pickCity('Benghazi');

      expect(viewModel.city, 'Benghazi');
      expect(viewModel.isHome, isFalse);
      expect(viewModel.query, isEmpty);
      expect(viewModel.params.city, 'Benghazi');
      expect(cars.calls.last, 'near Benghazi 32.9');

      await viewModel.pickCity('Benghazi');
      expect(cars.calls, hasLength(3), reason: 'it is shown already');
    });

    test('goes back to the own city when it is emptied', () async {
      await viewModel.locate();
      await viewModel.pickCity('Benghazi');
      await viewModel.clearSearch();

      expect(viewModel.city, 'Tripoli');
      expect(cars.calls.last, 'near Tripoli 32.9');

      viewModel.search('x');
      await viewModel.clearSearch();
      expect(viewModel.query, isEmpty);
      expect(cars.calls, hasLength(4), reason: 'nothing to read again');
    });

    test('works without the position too', () async {
      cars.locationError = CurrentLocationError.permissionDenied;
      await viewModel.locate();
      await viewModel.pickCity('Misrata');
      expect(shown(), ['of Misrata']);
      expect(viewModel.isHome, isFalse);

      await viewModel.clearSearch();
      expect(viewModel.stage, CarsStage.noPlace);
      expect(viewModel.city, isNull);
    });
  });

  test('a city picked while the customer is being located stays', () async {
    final locating = viewModel.locate();
    await viewModel.pickCity('Benghazi');
    await locating;

    expect(viewModel.city, 'Benghazi');
    expect(cars.calls, unorderedEquals(['place', 'near Benghazi null']));
  });

  test('a slow answer for a city the customer left is dropped', () async {
    final slow = Completer<List<CarModel>>();
    cars.onNear = (place) =>
        place.city == 'Tripoli' ? slow.future : Future.value([car('b')]);
    final locating = viewModel.locate();
    await pumpEventQueue();
    await viewModel.pickCity('Benghazi');
    slow.complete([car('t')]);
    await locating;

    expect(shown(), ['b']);
    expect(viewModel.stage, CarsStage.cars);
  });

  group('filters', () {
    setUp(() async {
      cars.onNear = (_) async =>
          [car('1', gps: true), car('2', category: 'economy', price: 30)];
      await viewModel.locate();
    });

    test('of the type are chosen on the page', () {
      viewModel.setCarType('economy');
      expect(shown(), ['2']);
      expect(viewModel.isFiltered, isFalse);

      viewModel.setCarType('luxury');
      expect(viewModel.stage, CarsStage.filteredOut);
    });

    test('of the filters page come with the dates', () {
      final params = CarSearchParams(
          city: 'Tripoli',
          pickupDate: DateTime(2027, 5, 1),
          returnDate: DateTime(2027, 5, 6));
      viewModel.apply((
        params: params,
        filters: const CarFilters(features: {CarFeature.gps}),
      ));
      expect(shown(), ['1']);
      expect(viewModel.isFiltered, isTrue);
      expect(viewModel.params.days, 5);

      viewModel.clearFilters();
      expect(shown(), ['1', '2']);
      expect(viewModel.params.days, 5);
    });

    test('apply to the found cars, or to all when nothing was found', () {
      viewModel.search('بنغ');
      expect(viewModel.carsToFilter, hasLength(2));
      viewModel.search('nothing');
      expect(viewModel.carsToFilter, hasLength(2));
      viewModel.search('bmw');
      expect(viewModel.carsToFilter, hasLength(2));
    });
  });

  test('says that a city has no cars', () async {
    cars.onNear = (_) async => const [];
    await viewModel.locate();
    expect(viewModel.stage, CarsStage.emptyCity);
  });

  test('groups the cars by kind, cheapest kinds first', () async {
    cars.onNear = (_) async => [
          car('suv'),
          car('sunny', category: 'other', model: 'Sunny'),
          car('rio', category: 'economy'),
          car('kind', kind: 'luxury'),
          car('van', category: 'van'),
          car('tesla', category: 'electric'),
          car('suv 2'),
        ];
    await viewModel.locate();

    expect([
      for (final group in viewModel.groups)
        '${group.kind}: ${group.cars.map((car) => car.id).join(', ')}'
    ], [
      'economy: rio',
      'compact: sunny',
      'suv: suv, suv 2',
      'luxury: kind',
      'electric: tesla',
      'van: van',
    ]);
  });

  group('a pull', () {
    test('reads the cars of the shown city without a loader', () async {
      await viewModel.pickCity('Misrata');
      viewModel.setCarType('suv');
      cars.calls.clear();
      cars.onNear = (_) async => [car('new')];
      final stages = <CarsStage>[];
      viewModel.addListener(() => stages.add(viewModel.stage));
      expect(await viewModel.refresh(), isTrue);
      expect(cars.calls, ['near Misrata null']);
      expect(shown(), ['new']);
      expect(viewModel.filters.carType, 'suv');
      expect(stages, [CarsStage.cars]);
    });

    test('without an answer keeps the cars', () async {
      await viewModel.locate();
      cars.onNear = (_) => throw Exception('no connection');
      expect(await viewModel.refresh(), isFalse);
      expect(viewModel.stage, CarsStage.cars);
    });

    test('recovers from an error', () async {
      cars.onNear = (_) => throw Exception('no connection');
      await viewModel.locate();
      expect(await viewModel.refresh(), isFalse);
      expect(viewModel.stage, CarsStage.failed);
      cars.onNear = (_) async => [car('1')];
      expect(await viewModel.refresh(), isTrue);
      expect(viewModel.stage, CarsStage.cars);
    });

    test('looks for the customer again while no place is known', () async {
      cars.locationError = CurrentLocationError.serviceDisabled;
      await viewModel.locate();
      cars.locationError = null;
      expect(await viewModel.refresh(), isTrue);
      expect(shown(), ['of Tripoli']);
    });

    test('gives way to another city', () async {
      await viewModel.locate();
      final slow = Completer<List<CarModel>>();
      cars.onNear = (_) => slow.future;
      final pulled = viewModel.refresh();
      cars.onNear = (_) async => [car('misrata')];
      await viewModel.pickCity('Misrata');
      slow.complete([car('tripoli')]);
      expect(await pulled, isTrue);
      expect(shown(), ['misrata']);
    });
  });

  test('back from the settings shows the cars once the location is on',
      () async {
    cars.locationError = CurrentLocationError.serviceDisabled;
    await viewModel.locate();
    cars.calls.clear();

    await viewModel.lookAgain();
    expect(cars.calls, isEmpty, reason: 'it is still off');

    cars.locationError = null;
    await viewModel.lookAgain();
    expect(viewModel.city, 'Tripoli');
    expect(viewModel.stage, CarsStage.cars);

    cars.calls.clear();
    await viewModel.lookAgain();
    expect(cars.calls, isEmpty, reason: 'nothing changed since');
  });
}
