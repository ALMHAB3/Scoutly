import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/data/flights_repository.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_results_view_model.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/flight_search.dart';

import 'fakes.dart';

void main() {
  late FakeFlightsRepository flights;
  setUp(() => flights = FakeFlightsRepository());

  Future<FlightResultsViewModel> open(List<FlightModel> found,
      {FlightSearchParams? params}) async {
    flights.onSearch = (_) async => (flights: found, isPartial: false);
    final results = FlightResultsViewModel(params ?? search(),
        flights: flights, comparison: comparison());
    await results.load(priceDropTitle: 'Cheaper');
    return results;
  }

  List<String> ids(FlightResultsViewModel results) =>
      [for (final flight in results.flights) flight.flightNumber];

  final priced = [
    flight('90', {'economy_price': 90, 'business_price': 150}),
    flight('60', {'economy_price': 60}),
    flight('1', {'economy_price': 1, 'price_currency': 'XXX'}),
    flight('40', {'economy_price': 40, 'price_currency': 'EUR'}),
  ];

  test('shows the cheapest in the currency of the customer first', () async {
    final results = await open(priced, params: search(passengers: 2));
    // 40 euros are 80 dollars; what cannot be compared comes last.
    expect(ids(results), ['ZT 60', 'ZT 40', 'ZT 90', 'ZT 1']);
    expect(flights.calls, ['search MRA MJI 9/5', 'prices of 4: Cheaper']);
    expect(results.isLoading, isFalse);
  });

  test('a cabin that is not offered is not replaced by economy', () async {
    final results = await open(priced, params: search(seatClass: 'business'));
    expect(ids(results).first, 'ZT 90');
  });

  test('a way there is not compared with a round trip', () async {
    final results = await open([
      flight('9', {'economy_price': 1}),
      flight('10', {'economy_price': 500}),
    ], params: search(returnDate: DateTime(2027, 9, 9)));
    // No price to go by, so the order of their numbers.
    expect(ids(results), ['ZT 10', 'ZT 9']);
  });

  test('or the fastest first', () async {
    final results = await open([
      flight('1', {'duration_minutes': 90}),
      flight('2', {'duration_minutes': 30}),
    ]);
    results.setSort(FlightSort.fastest);
    expect(results.sort, FlightSort.fastest);
    expect(ids(results), ['ZT 2', 'ZT 1']);
  });

  test('the price of a person includes taxes and fees', () async {
    final results = await open(priced, params: search(passengers: 2));
    // (2 × 90 × 1.12 + 12) ÷ 2
    expect(results.pricePerPerson(priced.first), closeTo(106.8, 0.001));
    expect(results.isAvailable(flight('1', {'seats_available': 1})), isFalse);
    expect(results.isAvailable(flight('1', {'seats_available': 2})), isTrue);
  });

  test('counts the airlines', () async {
    final results = await open([
      flight('1', {'airline': 'One '}),
      flight('2', {'airline': 'one'}),
      flight('3', {'airline': 'Two'}),
      flight('4', {'airline': ''}),
    ]);
    expect(results.airlines, 2);
  });

  test('says when a source is silent', () async {
    flights.onSearch = (_) async => (flights: [flight('1')], isPartial: true);
    final results = FlightResultsViewModel(search(),
        flights: flights, comparison: comparison());
    await results.load(priceDropTitle: '');
    expect(results.isPartial, isTrue);
  });

  test('a failed search can be repeated and then checks the prices', () async {
    flights.onSearch = (_) async => throw StateError('offline');
    final results = FlightResultsViewModel(search(),
        flights: flights, comparison: comparison());
    await results.load(priceDropTitle: 'Cheaper');
    expect(results.hasFailed, isTrue);
    expect(results.flights, isEmpty);
    expect(flights.calls, ['search MRA MJI 9/5']);

    flights.onSearch = (_) async => (flights: [flight('1')], isPartial: false);
    await results.retry();
    expect(results.hasFailed, isFalse);
    expect(flights.calls.last, 'prices of 1: Cheaper');
  });

  test('another day is another search', () async {
    final results = await open([flight('1')],
        params: search(returnDate: DateTime(2027, 9, 9)));
    flights.calls.clear();
    await results.selectDay(DateTime(2027, 9, 5, 14));
    expect(flights.calls, isEmpty);
    await results.selectDay(DateTime(2027, 9, 9));
    expect(flights.calls.first, 'search MRA MJI 9/9');
    expect(results.params.departureDate, DateTime(2027, 9, 9));
    expect(results.params.returnDate, DateTime(2027, 9, 9));
  });

  test('leaving after the way back moves it, for a trip as long as before',
      () async {
    final results = await open([flight('1')],
        params: search(returnDate: DateTime(2027, 9, 9)));
    flights.calls.clear();
    await results.selectDay(DateTime(2027, 9, 10));
    expect(flights.calls.first, 'search MRA MJI 9/10');
    expect(results.params.departureDate, DateTime(2027, 9, 10));
    expect(results.params.returnDate, DateTime(2027, 9, 14));
    // Earlier again: the way back is still possible.
    await results.selectDay(DateTime(2027, 9, 8));
    expect(results.params.returnDate, DateTime(2027, 9, 14));
  });

  test('another way back is another search', () async {
    final results = await open([flight('1')],
        params: search(returnDate: DateTime(2027, 9, 9)));
    flights.calls.clear();
    await results.selectReturn(DateTime(2027, 9, 9, 8));
    expect(flights.calls, isEmpty);
    await results.selectReturn(DateTime(2027, 9, 20));
    expect(flights.calls.first, 'search MRA MJI 9/5');
    expect(results.params.departureDate, DateTime(2027, 9, 5));
    expect(results.params.returnDate, DateTime(2027, 9, 20));
  });

  test('a day replaces the flexible months', () async {
    final results = await open([flight('1')],
        params: FlightSearchParams(
          originCode: 'MRA',
          originCity: 'Misrata',
          destinationCode: 'MJI',
          destinationCity: 'Tripoli',
          departureDate: DateTime(2027, 9),
          flexibleDepartureMonths: [DateTime(2027, 9)],
          flexibleTripDurationDays: 2,
          flexibleWeekendsOnly: true,
        ));
    await results.selectDay(DateTime(2027, 9, 3));
    expect(results.params.isFlexible, isFalse);
    expect(results.params.departureDate, DateTime(2027, 9, 3));
    expect(results.params.returnDate, isNull);
  });

  test('a day of flexible months keeps the length of the trip', () async {
    final results = await open([flight('1')],
        params: FlightSearchParams(
          originCode: 'MRA',
          originCity: 'Misrata',
          destinationCode: 'MJI',
          destinationCity: 'Tripoli',
          departureDate: DateTime(2027, 9),
          returnDate: DateTime(2027, 9, 3),
          isRoundTrip: true,
          flexibleDepartureMonths: [DateTime(2027, 9)],
          flexibleTripDurationDays: 2,
        ));
    await results.selectDay(DateTime(2027, 9, 2));
    expect(results.params.returnDate, DateTime(2027, 9, 4));
    expect(results.params.isRoundTrip, isTrue);
  });

  test('an older answer does not replace the current one', () async {
    final first = Completer<FlightAnswer>();
    flights.onSearch = (params) => params.departureDate.day == 5
        ? first.future
        : Future.value((flights: [flight('2')], isPartial: false));
    final results = FlightResultsViewModel(search(),
        flights: flights, comparison: comparison());
    final earlier = results.load(priceDropTitle: '');
    await results.selectDay(DateTime(2027, 9, 6));
    first.complete((flights: [flight('1')], isPartial: true));
    await earlier;
    expect(ids(results), ['ZT 2']);
    expect(results.isPartial, isFalse);
  });

  test('a closed page ignores the answer', () async {
    final answer = Completer<FlightAnswer>();
    flights.onSearch = (_) => answer.future;
    final results = FlightResultsViewModel(search(),
        flights: flights, comparison: comparison());
    final loading = results.load(priceDropTitle: '');
    results.dispose();
    answer.complete((flights: [flight('1')], isPartial: false));
    await loading;
    expect(flights.calls, ['search MRA MJI 9/5']);
  });

  group('a pull', () {
    test('searches again without a loader', () async {
      final results = await open([flight('90')]);
      flights.calls.clear();
      flights.onSearch =
          (_) async => (flights: [flight('80')], isPartial: true);
      final loaders = <bool>[];
      results.addListener(() => loaders.add(results.isLoading));
      expect(await results.refresh(), isTrue);
      expect(ids(results), ['ZT 80']);
      expect(results.isPartial, isTrue);
      expect(flights.calls, ['search MRA MJI 9/5', 'prices of 1: Cheaper']);
      expect(loaders, everyElement(isFalse));
    });

    test('without an answer keeps the flights', () async {
      final results = await open([flight('90')]);
      flights.onSearch = (_) => throw Exception('no connection');
      expect(await results.refresh(), isFalse);
      expect(ids(results), ['ZT 90']);
      expect(results.hasFailed, isFalse);
    });

    test('recovers from an error', () async {
      final results = FlightResultsViewModel(search(),
          flights: flights, comparison: comparison());
      flights.onSearch = (_) => throw Exception('no connection');
      await results.load(priceDropTitle: 'Cheaper');
      expect(await results.refresh(), isFalse);
      expect(results.hasFailed, isTrue);
      flights.onSearch =
          (_) async => (flights: [flight('90')], isPartial: false);
      expect(await results.refresh(), isTrue);
      expect(results.hasFailed, isFalse);
      expect(ids(results), ['ZT 90']);
    });

    test('gives way to another day', () async {
      final results = await open([flight('90')]);
      final slow = Completer<FlightAnswer>();
      flights.onSearch = (_) => slow.future;
      final pulled = results.refresh();
      flights.onSearch =
          (_) async => (flights: [flight('70')], isPartial: false);
      await results.selectDay(DateTime(2027, 9, 6));
      slow.complete((flights: [flight('90')], isPartial: false));
      expect(await pulled, isTrue);
      expect(ids(results), ['ZT 70']);
    });
  });
}
