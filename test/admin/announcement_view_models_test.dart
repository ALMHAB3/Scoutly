import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/admin/view_models/announcement_view_models.dart';
import 'package:scoutly/models/announcement_model.dart';

import 'fakes.dart';

void main() {
  test('the list is read again after an announcement was deleted', () async {
    final fake = FakeAnnouncements()
      ..list = ApiResult.success(const [Announcement(id: '4')]);
    final board = AdminAnnouncementsViewModel(announcements: fake);
    await board.reload();
    expect(board.items, hasLength(1));
    expect(board.pictureUrl('/a'), 'https://server/a');
    expect((await board.delete('4')).isSuccess, isTrue);
    await pumpEventQueue();
    expect(fake.calls, ['all', ('delete', '4'), 'all']);
    fake.calls.clear();
    fake.stored = ApiResult.failure('no');
    expect((await board.delete('4')).errorMessage, 'no');
    expect(fake.calls, [('delete', '4')]);
  });

  group('the form', () {
    AnnouncementEditorViewModel form(
      FakeAnnouncements fake, {
      Announcement item = const Announcement(),
      FakeCatalog? catalog,
      Future<XFile?> Function()? pick,
    }) =>
        AnnouncementEditorViewModel(
          item: item,
          announcements: fake,
          catalog: catalog ?? FakeCatalog(),
          pickPicture: pick ?? () async => XFile.fromData(Uint8List(1)),
        );

    Future<bool> save(
      AnnouncementEditorViewModel form, {
      String title = 'Hello',
      String titleAr = '',
      String link = '',
      String order = '0',
    }) =>
        form.save(
          title: title,
          titleAr: titleAr,
          body: ' text ',
          bodyAr: '',
          link: link,
          order: order,
        );

    test('stores what was written', () async {
      final fake = FakeAnnouncements();
      final editor = form(fake)
        ..startsOn = DateTime(2027, 1, 5)
        ..endsOn = DateTime(2027, 1, 5)
        ..isActive = false;
      expect(editor.isNew, isTrue);
      final saving = save(editor, order: ' 3 ', link: 'https://ignored.ly');
      expect(editor.isSaving, isTrue);
      expect(await saving, isTrue);
      expect(fake.saved!.toJson(), {
        'title': 'Hello',
        'title_ar': '',
        'body': 'text',
        'body_ar': '',
        'image_url': '',
        'target': 'none',
        'link_url': '',
        'offer_id': '',
        'starts_on': '2027-01-05',
        'ends_on': '2027-01-05',
        'is_active': false,
        'sort_order': 3,
      });
    });

    test('is not stored with a mistake', () async {
      final fake = FakeAnnouncements();
      final editor = form(fake);
      expect(await save(editor, title: ' '), isFalse);
      expect(editor.problem, AnnouncementProblem.checkInput);
      expect(await save(editor, order: 'x'), isFalse);
      editor.pictureLink = 'http://a.ly/1.jpg';
      expect(await save(editor), isFalse);
      editor.pictureLink = '';
      editor.target = AnnouncementTarget.url;
      expect(await save(editor), isFalse, reason: 'its link is missing');
      expect(await save(editor, link: 'https://a.ly'), isTrue);
      expect(editor.problem, isNull);
      expect(fake.saved!.linkUrl, 'https://a.ly');

      fake.saved = null;
      editor
        ..startsOn = DateTime(2027, 1, 5)
        ..endsOn = DateTime(2027, 1, 4);
      expect(await save(editor, link: 'https://a.ly'), isFalse);
      expect(editor.problem, AnnouncementProblem.dates);
      expect(fake.saved, isNull);
    });

    test('a refusal of the server keeps the form open', () async {
      final fake = FakeAnnouncements()..stored = ApiResult.failure('no');
      final editor = form(fake);
      expect(await save(editor), isFalse);
      expect(editor.isSaving, isFalse);
      expect(editor.problem, AnnouncementProblem.refused);
      expect(editor.serverError, 'no');
    });

    test('links are complete https addresses', () {
      for (final (text, problem) in [
        ('', LinkProblem.missing),
        ('a.ly', LinkProblem.invalid),
        ('http://a.ly', LinkProblem.invalid),
        ('https://', LinkProblem.invalid),
        (' https://a.ly/x ', null),
      ]) {
        expect(AnnouncementEditorViewModel.linkProblem(text), problem,
            reason: text);
      }
    });

    test('an uploaded picture replaces the link, and both can be removed',
        () async {
      final fake = FakeAnnouncements();
      final editor = form(fake)..pictureLink = 'https://a.ly/1.jpg';
      expect(editor.shownPicture, 'https://a.ly/1.jpg');
      final choosing = editor.choosePicture();
      await pumpEventQueue(times: 1);
      await choosing;
      expect(editor.isUploading, isFalse);
      expect(editor.hasUpload, isTrue);
      expect(editor.shownPicture, 'https://server/api/pictures/1');
      await save(editor);
      expect(fake.saved!.imageUrl, '/api/pictures/1');
      editor.removePicture();
      expect(editor.hasUpload, isFalse);
      expect(editor.pictureLink, '');
      expect(editor.shownPicture, isNull);
      editor.pictureLink = 'not a link';
      expect(editor.shownPicture, isNull);
    });

    test('a picture that cannot be opened or stored is reported', () async {
      final fake = FakeAnnouncements()..uploaded = ApiResult.failure('large');
      final editor = form(fake);
      await editor.choosePicture();
      expect(editor.pictureProblem, PictureProblem.refused);
      expect(editor.serverPictureError, 'large');
      final broken = form(fake, pick: () => throw StateError('no gallery'));
      await broken.choosePicture();
      expect(broken.pictureProblem, PictureProblem.unreadable);
      final cancelled = form(fake, pick: () async => null);
      await cancelled.choosePicture();
      expect(cancelled.pictureProblem, isNull);
      expect(fake.calls, ['upload']);
    });

    test('offers are read when an announcement leads to one', () async {
      final catalog = FakeCatalog()..offerList = ApiResult.failure('offline');
      final fake = FakeAnnouncements();
      final editor = form(fake, catalog: catalog);
      expect(catalog.calls, isEmpty);
      editor.target = AnnouncementTarget.offer;
      await pumpEventQueue();
      expect(editor.offersFailed, isTrue);
      expect(editor.offersError, 'offline');
      catalog.offerList = ApiResult.success([offer()]);
      await editor.loadOffers();
      expect(editor.offersFailed, isFalse);
      expect(editor.offers, hasLength(1));
      expect(await save(editor), isFalse, reason: 'no offer chosen');
      editor.offerId = 'tripoli';
      expect(editor.chosenOffer, 'tripoli');
      expect(await save(editor), isTrue);
      expect(fake.saved!.offerId, 'tripoli');
      editor
        ..target = AnnouncementTarget.none
        ..target = AnnouncementTarget.offer;
      await pumpEventQueue();
      expect(catalog.calls, ['offers', 'offers'], reason: 'read already');
    });

    test('an announcement of an offer reads the offers at once', () async {
      final catalog = FakeCatalog();
      final editor = form(FakeAnnouncements(),
          catalog: catalog,
          item: const Announcement(
              id: '4',
              imageUrl: '/api/pictures/7',
              target: AnnouncementTarget.offer,
              offerId: 'deleted'));
      await pumpEventQueue();
      expect(editor.isNew, isFalse);
      expect(editor.hasUpload, isTrue);
      expect(editor.pictureLink, '');
      expect(catalog.calls, ['offers']);
      expect(editor.chosenOffer, isNull, reason: 'that offer is gone');
      expect(await save(editor), isFalse);
    });

    test('its offer is kept while the offers cannot be read', () async {
      final fake = FakeAnnouncements();
      final editor = form(fake,
          catalog: FakeCatalog()..offerList = ApiResult.failure('offline'),
          item: const Announcement(
              id: '4', target: AnnouncementTarget.offer, offerId: 'tripoli'));
      await pumpEventQueue();
      expect(await save(editor), isTrue);
      expect(fake.saved!.offerId, 'tripoli');
    });
  });
}
