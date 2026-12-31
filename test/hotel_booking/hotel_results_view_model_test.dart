import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/price_comparison.dart';
import 'package:scoutly/features/hotel_booking/data/hotels_repository.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_results_view_model.dart';
import 'package:scoutly/models/exchange_rates.dart';
import 'package:scoutly/models/hotel_model.dart';
import 'package:scoutly/models/hotel_search.dart';

import 'fakes.dart';

HotelModel _priced(String id, Object? price, String currency) =>
    hotel(id, {'price_per_night': price, 'price_currency': currency});

void main() {
  late FakeHotelsRepository hotels;

  setUp(() => hotels = FakeHotelsRepository());

  HotelResultsViewModel open({PriceComparison? prices}) =>
      HotelResultsViewModel(hotels: hotels, comparison: prices ?? comparison());

  List<String> ids(HotelResultsViewModel viewModel) =>
      [for (final hotel in viewModel.hotels) hotel.id];

  test('sorts and filters by the price in the chosen currency', () async {
    hotels.onSearch = (_) async => FakeHotelsRepository.answer([
          _priced('budget', 49, 'EUR'), // 98 USD
          _priced('mid-start', 50, 'EUR'), // 100 USD
          _priced('mid-end', 249.999, 'USD'),
          _priced('luxury', 125, 'EUR'), // 250 USD
          _priced('unknown', 1, 'XXX'),
        ]);
    final viewModel = open();
    addTearDown(viewModel.dispose);
    await viewModel.search(stay());
    viewModel.setSort(HotelSort.priceHigh);
    expect(ids(viewModel),
        ['luxury', 'mid-end', 'mid-start', 'budget', 'unknown']);
    viewModel.setSort(HotelSort.priceLow);
    expect(ids(viewModel).first, 'budget');
    viewModel.setFilter(HotelFilter.budget);
    expect(ids(viewModel), ['budget']);
    viewModel.setFilter(HotelFilter.midRange);
    expect(ids(viewModel), ['mid-start', 'mid-end']);
    viewModel.setFilter(HotelFilter.luxury);
    expect(ids(viewModel), ['luxury']);
    viewModel.comparison.setCurrency('EUR');
    expect(ids(viewModel), isEmpty);
    viewModel.setFilter(HotelFilter.all);
    expect(ids(viewModel), hasLength(5));
  });

  test('late rates do not remove hotels the server chose', () async {
    final pending = Completer<ExchangeRates>();
    hotels.onSearch = (_) async => FakeHotelsRepository.answer(
        [_priced('eur', 20, 'EUR'), _priced('usd', 80, 'USD')]);
    final viewModel = open(prices: comparison(load: () => pending.future))
      ..setFilter(HotelFilter.budget);
    addTearDown(viewModel.dispose);
    await viewModel.search(stay());
    expect(hotels.prices, (null, 99.999999));
    expect(ids(viewModel), unorderedEquals(['eur', 'usd']));
    pending.complete(rates());
    await Future<void>.delayed(Duration.zero);
    expect(ids(viewModel), unorderedEquals(['eur', 'usd']));
  });

  testWidgets('asks the server for the price range a moment later',
      (tester) async {
    final viewModel = open();
    await viewModel.search(stay());
    viewModel.setFilter(HotelFilter.budget);
    viewModel.setFilter(HotelFilter.midRange);
    viewModel.setFilter(HotelFilter.midRange);
    await tester.pump(const Duration(milliseconds: 250));
    expect(hotels.calls, ['search Tripoli USD', 'search Tripoli USD']);
    expect(hotels.prices, (100, 249.999999));

    viewModel.comparison.setCurrency('EUR');
    await tester.pump(const Duration(milliseconds: 250));
    expect(hotels.calls.last, 'search Tripoli EUR');

    viewModel.setFilter(HotelFilter.luxury);
    viewModel.dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(hotels.calls, hasLength(3));
  });

  test('keeps what the server warns of, and says when it cannot search',
      () async {
    hotels.onSearch = (_) async => FakeHotelsRepository.answer(const [],
        warnings: ['Some hotels are missing'], failed: true);
    final viewModel = open();
    addTearDown(viewModel.dispose);
    await viewModel.search(stay());
    expect(viewModel.warnings, ['Some hotels are missing']);
    expect(viewModel.hasFailed, isTrue);
  });

  test('a failed search leaves no hotels of an earlier one', () async {
    final viewModel = open();
    addTearDown(viewModel.dispose);
    await viewModel.search(stay());
    expect(viewModel.hotels, hasLength(1));

    hotels.onSearch = (_) async => throw StateError('offline');
    final searching = viewModel.search(stay(city: 'Sabha'));
    expect(viewModel.isLoading, isTrue);
    expect(viewModel.hotels, isEmpty);
    await searching;
    expect(viewModel.isLoading, isFalse);
    expect(viewModel.hasFailed, isTrue);
    expect(viewModel.hotels, isEmpty);

    hotels.onSearch = (_) async => FakeHotelsRepository.answer([hotel('2')]);
    await viewModel.retry();
    expect(hotels.calls.last, 'search Sabha USD');
    expect(viewModel.hasFailed, isFalse);
    expect(ids(viewModel), ['2']);
  });

  test('a late answer does not replace a newer one', () async {
    final slow = Completer<HotelAnswer>();
    hotels.onSearch = (params) => params.city == 'Tripoli'
        ? slow.future
        : Future.value(FakeHotelsRepository.answer([hotel('new')]));
    final viewModel = open();
    addTearDown(viewModel.dispose);
    final first = viewModel.search(stay());
    await viewModel.search(stay(city: 'Sabha'));
    slow.complete(FakeHotelsRepository.answer([hotel('old')]));
    await first;
    expect(ids(viewModel), ['new']);
    expect(viewModel.isLoading, isFalse);
  });

  testWidgets('hotels nearby come closest first and are filtered here',
      (tester) async {
    hotels.onNear = () async => [
          hotel('far').withDistanceMeters(900),
          hotel('close', {'price_per_night': 20}).withDistanceMeters(100),
        ];
    final viewModel = open();
    await viewModel.searchNearby(stay(), latitude: 32.3, longitude: 15);
    expect(hotels.calls, ['near 32.3 15.0']);
    expect(viewModel.sort, HotelSort.distance);
    expect(ids(viewModel), ['close', 'far']);

    viewModel.setFilter(HotelFilter.midRange);
    await tester.pump(const Duration(seconds: 1));
    expect(ids(viewModel), ['far']);
    expect(hotels.calls, hasLength(1), reason: 'not searched in a city');

    hotels.onNear = () async => throw StateError('offline');
    await viewModel.searchNearby(stay(), latitude: 32.3, longitude: 15);
    expect(viewModel.hasFailed, isTrue);
    expect(ids(viewModel), isEmpty);
    viewModel.dispose();
  });

  test('without a search there is nothing to repeat', () async {
    final viewModel = open();
    addTearDown(viewModel.dispose);
    await viewModel.retry();
    expect(hotels.calls, isEmpty);
  });

  group('a pull', () {
    test('searches again without a loader', () async {
      final viewModel = open();
      addTearDown(viewModel.dispose);
      await viewModel.search(stay());
      hotels.calls.clear();
      hotels.onSearch =
          (_) async => FakeHotelsRepository.answer([hotel('new')]);
      final loaders = <bool>[];
      viewModel.addListener(() => loaders.add(viewModel.isLoading));
      expect(await viewModel.refresh(), isTrue);
      expect(hotels.calls, ['search Tripoli USD']);
      expect(ids(viewModel), ['new']);
      expect(loaders, everyElement(isFalse));
    });

    test('looks around the same place after a search nearby', () async {
      final viewModel = open();
      addTearDown(viewModel.dispose);
      await viewModel.searchNearby(stay(), latitude: 32, longitude: 15);
      hotels.calls.clear();
      expect(await viewModel.refresh(), isTrue);
      expect(hotels.calls, ['near 32.0 15.0']);
      expect(ids(viewModel), ['near']);
    });

    test('without an answer keeps the hotels', () async {
      final viewModel = open();
      addTearDown(viewModel.dispose);
      expect(await viewModel.refresh(), isTrue, reason: 'nothing to repeat');
      await viewModel.search(stay());
      for (final failing in <Future<HotelAnswer> Function(HotelSearchParams)>[
        (_) => throw Exception('no connection'),
        (_) async => FakeHotelsRepository.answer(const [], failed: true),
      ]) {
        hotels.onSearch = failing;
        expect(await viewModel.refresh(), isFalse);
        expect(ids(viewModel), ['1']);
        expect(viewModel.hasFailed, isFalse);
      }
    });
  });
}
