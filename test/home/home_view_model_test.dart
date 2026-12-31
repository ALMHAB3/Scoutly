import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/home/view_models/home_view_model.dart';
import 'package:scoutly/models/announcement_model.dart';
import 'package:scoutly/models/attraction_model.dart';

import 'fakes.dart';

void main() {
  late FakeHomeRepository home;
  late HomeViewModel page;
  setUp(() {
    home = FakeHomeRepository();
    page = HomeViewModel(home: home);
  });

  List<String> shownOffers() => [for (final offer in page.offers) offer.id];

  test('it reads the offers, the landmarks and the board', () async {
    home
      ..storedOffers = ApiResult.success([offer('a')])
      ..storedMonuments = [
        AttractionModel.fromJson(const {'id': 'arch'})
      ]
      ..storedAnnouncements =
          ApiResult.success(const [Announcement(id: '1', title: 'Sale')]);
    expect(page.isLoadingOffers, isTrue);
    expect(page.isLoadingMonuments, isTrue);

    await page.load();
    expect(home.calls, ['offers', 'monuments', 'announcements']);
    expect(shownOffers(), ['a']);
    expect(page.monuments, hasLength(1));
    expect(page.announcements.single.title, 'Sale');
    expect(page.isLoadingOffers || page.isLoadingMonuments, isFalse);
    expect(page.offersFailed || page.monumentsFailed, isFalse);
  });

  test('featured offers come first, then the cheaper ones', () async {
    home.storedOffers = ApiResult.success([
      offer('dear', price: 900),
      offer('featured, dear', price: 950, featured: true),
      offer('cheap', price: 100),
      offer('featured, cheap', price: 300, featured: true),
    ]);
    await page.loadOffers();
    expect(
        shownOffers(), ['featured, cheap', 'featured, dear', 'cheap', 'dear']);
  });

  test('a refused section can be read again without the others', () async {
    home
      ..storedOffers = ApiResult.failure('offline')
      ..storedMonuments = null
      ..storedAnnouncements = ApiResult.failure('offline');
    await page.load();
    expect(page.offersFailed, isTrue);
    expect(page.monumentsFailed, isTrue);
    expect(page.isLoadingOffers || page.isLoadingMonuments, isFalse);
    expect(page.announcements, isEmpty);

    home
      ..storedOffers = ApiResult.success([offer('a')])
      ..storedMonuments = []
      ..calls.clear();
    await page.loadOffers();
    await page.loadMonuments();
    expect(home.calls, ['offers', 'monuments']);
    expect(page.offersFailed || page.monumentsFailed, isFalse);
  });

  test('the board stays as it was when reading it again fails', () async {
    home.storedAnnouncements =
        ApiResult.success(const [Announcement(id: '1', title: 'Sale')]);
    await page.load();
    home.storedAnnouncements = ApiResult.failure('offline');
    await page.load();
    expect(page.announcements, hasLength(1));
  });

  group('an announced offer', () {
    const announcement =
        Announcement(target: AnnouncementTarget.offer, offerId: 'b');

    test('is found among the offers on the page', () async {
      home.storedOffers = ApiResult.success([offer('a'), offer('b')]);
      await page.loadOffers();
      expect((await page.offerOf(announcement))?.id, 'b');
      expect(home.calls, ['offers']);
    });

    test('is read first when the page has no offers', () async {
      home.storedOffers = ApiResult.success([offer('b')]);
      expect((await page.offerOf(announcement))?.id, 'b');
      expect(home.calls, ['offers']);
    });

    test('may be gone', () async {
      home.storedOffers = ApiResult.success([offer('a')]);
      expect(await page.offerOf(announcement), isNull);
    });
  });

  test('pictures of the server get their full address', () {
    expect(page.pictureUrl('/media/1'), 'https://server/media/1');
  });

  test('a pull without an answer keeps what the page shows', () async {
    home
      ..storedOffers = ApiResult.success([offer('a')])
      ..storedMonuments = [
        AttractionModel.fromJson(const {'id': 'arch'})
      ];
    await page.load();
    expect(await page.load(), isTrue);
    home
      ..storedOffers = ApiResult.failure('offline')
      ..storedMonuments = null
      ..storedAnnouncements = ApiResult.failure('offline');
    expect(await page.load(), isFalse);
    expect(shownOffers(), ['a']);
    expect(page.monuments, hasLength(1));
    expect(page.offersFailed, isFalse);
  });
}
