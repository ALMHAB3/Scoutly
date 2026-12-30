import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/admin/view_models/admin_catalog_view_models.dart';
import 'package:scoutly/features/admin/view_models/catalog_editor_view_models.dart';
import 'package:scoutly/models/announcement_model.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:scoutly/models/offer_stop.dart';

import 'fakes.dart';

void main() {
  group('the offers', () {
    test('come with the flights that can be linked to them', () async {
      final fake = FakeCatalog();
      final offers = AdminOffersViewModel(catalog: fake);
      await offers.reload();
      expect(fake.calls, ['offers', 'flights']);
      expect(offers.items, hasLength(1));
      expect(offers.flights, hasLength(1));

      fake.flightList = ApiResult.failure('no flights');
      await offers.reload();
      expect(offers.error, 'no flights');
      fake.offerList = ApiResult.failure('no offers');
      await offers.reload();
      expect(offers.error, 'no offers');
    });

    test('are read again after every stored change', () async {
      final fake = FakeCatalog();
      final offers = AdminOffersViewModel(catalog: fake);
      expect((await offers.save(offer(), id: 'x')).isSuccess, isTrue);
      await pumpEventQueue();
      expect(fake.calls, [('save', 'Tripoli week', 'x'), 'offers', 'flights']);
      fake.calls.clear();
      fake.stored = ApiResult.failure('no');
      expect((await offers.delete('x')).errorMessage, 'no');
      await pumpEventQueue();
      expect(fake.calls, [('delete', 'x')]);
    });

    test('monuments work the same way', () async {
      final fake = FakeCatalog();
      final places = AdminMonumentsViewModel(catalog: fake);
      await places.reload();
      expect(places.items!.single.id, 'arch');
      await places.save(places.items!.single);
      await places.delete('arch');
      await pumpEventQueue();
      expect(fake.calls, containsAllInOrder([('save', 'Arch', null)]));
      expect(fake.calls, contains(('delete', 'arch')));
      expect(fake.calls.where((call) => call == 'monuments'), hasLength(3));
    });

    test('one that is not on the board gets a draft with its own words',
        () async {
      final board = FakeAnnouncements();
      final offers =
          AdminOffersViewModel(catalog: FakeCatalog(), announcements: board);
      final draft = (await offers.announcementOf(offer({
        'title_ar': 'أسبوع',
        'image_url': 'https://a.ly/1.jpg',
      })))
          .data!;
      expect(board.calls, isEmpty);
      expect(draft.id, '');
      expect(draft.title, 'Tripoli week');
      expect(draft.titleAr, 'أسبوع');
      expect(draft.body, 'A week');
      expect(draft.imageUrl, 'https://a.ly/1.jpg');
      expect(draft.target, AnnouncementTarget.offer);
      expect(draft.offerId, 'tripoli');
    });

    test('an announced one opens its running announcement', () async {
      final board = FakeAnnouncements();
      final offers =
          AdminOffersViewModel(catalog: FakeCatalog(), announcements: board);
      Announcement of(String id, String status, {String offer = 'tripoli'}) =>
          Announcement.fromJson({
            'id': id,
            'status': status,
            'target': 'offer',
            'offer_id': offer,
          });
      Future<String?> opened() async =>
          (await offers.announcementOf(offer({'announced': true}))).data?.id;
      board.list = ApiResult.success([
        of('1', 'live', offer: 'other'),
        of('2', 'ended'),
        of('3', 'scheduled'),
      ]);
      expect(await opened(), '3');
      board.list = ApiResult.success([of('2', 'ended')]);
      expect(await opened(), '2');
      board.list = ApiResult.success(const []);
      expect(await opened(), '', reason: 'it was deleted: a new draft');
      board.list = ApiResult.failure('offline');
      expect(
          (await offers.announcementOf(offer({'announced': true})))
              .errorMessage,
          'offline');
    });

    test('long words are cut to what the server accepts', () {
      final draft = Announcement.forOffer(offer({
        'title': 'a' * 121,
        'title_ar': 'ع' * 120,
        'description': '${'b' * 998}👨‍👩‍👧 tail',
        'image_url': 'http://a.ly/1.jpg',
      }));
      expect(draft.title, '${'a' * 119}…');
      expect(draft.titleAr, 'ع' * 120);
      expect(draft.body, '${'b' * 998}…', reason: 'never half a character');
      expect(draft.imageUrl, '');
    });
  });

  group('the offer form', () {
    test('a new offer starts with a week and is not on the board', () {
      final form = OfferEditorViewModel();
      expect(form.isNew, isTrue);
      expect(form.text(CatalogField.durationNights), '7');
      expect(form.text(CatalogField.rating), '0.0');
      expect(form.text(CatalogField.category), 'city');
      expect(form.text(CatalogField.hotelPricePerNight), '');
      expect(form.isAnnounced, isFalse);
      expect(form.showsTotal, isFalse);
    });

    test('a template is a new offer; its flight is found by its listing', () {
      final template = offer({'flight_listing_id': 5, 'announced': true});
      final form = OfferEditorViewModel(
          template: template, flights: [flight(id: 4), flight()]);
      expect(form.isNew, isTrue);
      expect(form.isAnnounced, isFalse);
      expect(form.flight?.partnerListingId, 5);
      expect(form.text(CatalogField.hotelPricePerNight), '50.0');
      expect(form.total, 190);
    });

    test('one price for everything is spread over the nights', () {
      final form = OfferEditorViewModel(
          offer: offer({
        'hotel_price_per_night': 0,
        'price_per_person': 500,
        'duration_nights': 3,
        'announced': true,
      }));
      expect(form.isNew, isFalse);
      expect(form.isAnnounced, isTrue);
      expect(form.text(CatalogField.hotelPricePerNight), '166.67');
    });

    test('says what is wrong with a field', () {
      final form = OfferEditorViewModel(offer: offer());
      CatalogProblem? problem(CatalogField field, String text) {
        form.write(field, text);
        return form.problem(field);
      }

      expect(problem(CatalogField.title, ' '), CatalogProblem.missing);
      expect(problem(CatalogField.titleAr, ''), isNull);
      for (final (field, text) in [
        (CatalogField.hotelPricePerNight, '-1'),
        (CatalogField.hotelPricePerNight, 'x'),
        (CatalogField.durationNights, '0'),
        (CatalogField.durationNights, '366'),
        (CatalogField.durationNights, '2.5'),
        (CatalogField.reviewCount, '1.5'),
        (CatalogField.rating, '5.1'),
        (CatalogField.originalPrice, '-3'),
      ]) {
        expect(problem(field, text), CatalogProblem.invalid,
            reason: '$field $text');
      }
      expect(problem(CatalogField.rating, '5'), isNull);
      expect(form.build(), isNull);
    });

    test('the price before is above the price now', () {
      final form = OfferEditorViewModel(offer: offer(), flights: [flight()]);
      form.write(CatalogField.originalPrice, '');
      expect(form.problem(CatalogField.originalPrice), isNull);
      form.write(CatalogField.originalPrice, '100');
      expect(form.total, 100);
      expect(form.problem(CatalogField.originalPrice),
          CatalogProblem.notAboveTotal);
      form.write(CatalogField.originalPrice, '150');
      expect(form.problem(CatalogField.originalPrice), isNull);
      form.flight = flight();
      expect(form.problem(CatalogField.originalPrice),
          CatalogProblem.notAboveTotal);
      expect(form.build(), isNull);
    });

    test('highlights are added once, several at a time', () {
      final form = OfferEditorViewModel(offer: offer());
      form.addTags('Beach, food ,, beach');
      form.addTags('FOOD, Sun');
      expect(form.tags, ['Beach', 'food', 'Sun']);
      form.removeTag('food');
      form.addArabicTags('بحر');
      expect(form.build()!.highlights, ['Beach', 'Sun']);
      expect(form.build()!.highlightsAr, ['بحر']);
    });

    test('builds the offer; stops after the last day move to it', () {
      final form = OfferEditorViewModel(offer: offer(), flights: [flight()])
        ..write(CatalogField.title, ' New ')
        ..write(CatalogField.category, ' ')
        ..write(CatalogField.originalPrice, '300')
        ..write(CatalogField.durationNights, '1')
        ..flight = flight()
        ..isFeatured = true
        ..isAnnounced = true
        ..stops = [
          for (final day in [5, 1])
            OfferStop.fromJson({'day': day, 'time': '09:00', 'name': 'S$day'}),
        ];
      expect(form.lastDay, 2);
      final built = form.build()!;
      expect(built.id, 'tripoli');
      expect(built.title, 'New');
      expect(built.category, 'city');
      expect(built.originalPricePerPerson, 300);
      expect(built.pricePerPerson, 140);
      expect(built.flightListingId, 5);
      expect(built.isFeatured, isTrue);
      expect(built.announced, isTrue);
      expect(built.itinerary.map((stop) => (stop.name, stop.day)),
          [('S1', 1), ('S5', 2)]);
    });
  });

  group('the monument form', () {
    test('builds a place; a free one has no fee', () {
      final form = MonumentEditorViewModel()
        ..write(CatalogField.title, 'Arch')
        ..write(CatalogField.location, 'Tripoli')
        ..write(CatalogField.categoryTag, 'Roman')
        ..write(CatalogField.description, 'Old')
        ..write(CatalogField.category, '')
        ..addTags('stone');
      expect(form.isNew, isTrue);
      final place = form.build()!;
      expect(place.name, 'Arch');
      expect(place.category, 'historical');
      expect(place.entryFee, isNull);
      expect(place.tags, ['stone']);
      form.write(CatalogField.entryFee, '12.5');
      expect(form.build()!.entryFee, 12.5);
      form.write(CatalogField.categoryTag, '');
      expect(form.build(), isNull);
    });

    test('edits a place', () {
      final form = MonumentEditorViewModel(
        monument: AttractionModel.fromJson(const {
          'id': 'arch',
          'name': 'Arch',
          'city': 'Tripoli',
          'rating': 4.5,
          'tags': ['old'],
        }),
      );
      expect(form.isNew, isFalse);
      expect(form.text(CatalogField.title), 'Arch');
      expect(form.text(CatalogField.rating), '4.5');
      expect(form.tags, ['old']);
    });
  });
}
