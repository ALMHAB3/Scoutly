import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/home/view_models/offers_view_model.dart';

import 'fakes.dart';

void main() {
  late FakeHomeRepository home;
  setUp(() => home = FakeHomeRepository());

  final stay = offer('stay', price: 460);
  final oldTown =
      offer('old town', price: 815, featured: true, category: 'cultural');
  final peak = offer('peak', price: 640, featured: true, category: 'mountain');

  OffersViewModel offers(PackagesListKind kind, {bool given = true}) =>
      OffersViewModel(
        PackagesListArgs(
            kind: kind, packages: given ? [stay, oldTown, peak] : const []),
        home: home,
      );

  List<String> visible(OffersViewModel list) =>
      [for (final offer in list.visible) offer.id];

  test('the offers of the home page are shown without asking again', () async {
    final list = offers(PackagesListKind.deals);
    await list.load();
    expect(home.calls, isEmpty);
    expect(visible(list), ['peak', 'old town', 'stay']);
    expect(list.categories, ['all', 'beach', 'cultural', 'mountain']);
  });

  test('ideas keep the order they came in', () {
    expect(
        visible(offers(PackagesListKind.ideas)), ['stay', 'old town', 'peak']);
  });

  test('an empty list is read from the server', () async {
    home.storedOffers = ApiResult.success([stay]);
    final list = offers(PackagesListKind.deals, given: false);
    final reading = list.load();
    expect(list.isLoading, isTrue);
    await reading;
    expect(list.isLoading, isFalse);
    expect(visible(list), ['stay']);
    expect(list.hasFailed, isFalse);
  });

  test('a category shows only its offers', () async {
    final list = offers(PackagesListKind.deals)..category = 'mountain';
    expect(visible(list), ['peak']);

    home.storedOffers = ApiResult.success([stay, peak]);
    await list.reload();
    expect(visible(list), ['peak']);

    home.storedOffers = ApiResult.success([stay]);
    await list.reload();
    expect(list.category, 'all');
    expect(visible(list), ['stay']);
  });

  test('a refusal is told until the next answer', () async {
    home.storedOffers = ApiResult.failure('offline');
    final list = offers(PackagesListKind.deals, given: false);
    await list.load();
    expect(list.hasFailed, isTrue);
    expect(list.visible, isEmpty);
    home.storedOffers = ApiResult.success([stay]);
    await list.reload();
    expect(list.hasFailed, isFalse);
  });

  test('a pull reads the offers again and keeps them without an answer',
      () async {
    final list = offers(PackagesListKind.deals);
    final loaders = <bool>[];
    list.addListener(() => loaders.add(list.isLoading));
    home.storedOffers = ApiResult.success([stay]);
    expect(await list.refresh(), isTrue);
    expect(visible(list), ['stay']);
    home.storedOffers = ApiResult.failure('offline');
    expect(await list.refresh(), isFalse);
    expect(visible(list), ['stay']);
    expect(list.hasFailed, isFalse);
    expect(loaders, everyElement(isFalse));
  });
}
