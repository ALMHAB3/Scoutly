import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/admin/view_models/announcement_view_models.dart';
import 'package:scoutly/features/admin/views/admin_announcements_tab.dart';
import 'package:scoutly/features/home/views/widgets/announcement_board.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/announcement_model.dart';
import 'package:scoutly/models/travel_package_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child, {String language = 'ar'}) => MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

void main() {
  test(
      'an announcement saved with an offer before that target existed opens it',
      () {
    Announcement read(String offer) =>
        Announcement.fromJson({'target': 'offers', 'offer_id': offer});
    expect(read('tripoli').target, AnnouncementTarget.offer);
    expect(read('').target, AnnouncementTarget.offers);
  });

  final ar = lookupAppLocalizations(const Locale('ar'));

  test('an announcement keeps its dates and falls back to the other language',
      () {
    final item = Announcement.fromJson({
      'id': 4,
      'title_ar': 'عنوان',
      'target': 'hotels',
      'starts_on': '2027-01-05',
      'is_active': true,
    });
    expect(item.displayTitle('en'), 'عنوان');
    expect(item.target, AnnouncementTarget.hotels);
    expect(item.toJson()['starts_on'], '2027-01-05');
    expect(item.toJson()['ends_on'], isNull);
    expect(Announcement.fromJson({'target': 'new-kind'}).target,
        AnnouncementTarget.none);
  });

  test('uploaded pictures get a full link, others keep theirs', () {
    expect(ApiService.absoluteUrl('https://example.com/a.jpg'),
        'https://example.com/a.jpg');
    expect(ApiService.absoluteUrl(_Server.image),
        allOf(startsWith('http'), endsWith(_Server.image)));
  });

  testWidgets('the board moves on, and its button opens the target',
      (tester) async {
    AnnouncementTarget? opened;
    await tester.pumpWidget(_app(AnnouncementBoard(
      pictureUrl: (address) => address,
      announcements: const [
        Announcement(
            id: '1', titleAr: 'أول', target: AnnouncementTarget.offers),
        Announcement(id: '2', titleAr: 'ثانٍ', bodyAr: 'نص الإعلان الثاني'),
      ],
      onOpenTarget: (item) => opened = item.target,
    )));
    await tester.tap(find.text('أول'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.announcementTargetOffers));
    await tester.pumpAndSettle();
    expect(opened, AnnouncementTarget.offers);

    await tester.pump(AnnouncementBoard.interval);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ثانٍ'));
    await tester.pumpAndSettle();
    expect(find.text('نص الإعلان الثاني'), findsWidgets);
    expect(find.text(ar.announcementTargetNone), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an announced offer shows its discount and opens at once',
      (tester) async {
    Announcement? opened;
    await tester.pumpWidget(_app(AnnouncementBoard(
      pictureUrl: (address) => address,
      announcements: const [
        Announcement(
          id: '1',
          titleAr: 'غدامس',
          target: AnnouncementTarget.offer,
          offerId: 'ghadames',
        ),
      ],
      offers: [
        TravelPackage.fromJson({
          'id': 'ghadames',
          'hotel_price_per_night': 100,
          'duration_nights': 2,
          'original_price_per_person': 250,
        }),
      ],
      onOpenTarget: (item) => opened = item,
    )));
    expect(find.text(ar.offerDiscount(20)), findsOneWidget);
    await tester.tap(find.text('غدامس'));
    expect(opened?.offerId, 'ghadames');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('long text at a large text size does not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(MediaQuery(
      data: const MediaQueryData(
          size: Size(320, 700), textScaler: TextScaler.linear(1.8)),
      child: AnnouncementBoard(
        pictureUrl: (address) => address,
        announcements: [
          Announcement(titleAr: 'عنوان طويل ' * 9, bodyAr: 'نص طويل ' * 90),
        ],
        onOpenTarget: (_) {},
      ),
    )));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the admin adds an announcement', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'admin'});
    SharedPreferences.setMockInitialValues({});
    final server = _Server();
    ApiService.instance.httpClientAdapterForTesting = server;
    await tester.pumpWidget(_app(AdminAnnouncementsTab(
      createEditor: ({item = const Announcement()}) =>
          AnnouncementEditorViewModel(
        item: item,
        pickPicture: () async => XFile.fromData(
          Uint8List.fromList([1, 2, 3]),
          name: 'a.png',
          mimeType: 'image/png',
        ),
      ),
    )));
    await _wait(tester);
    expect(find.text(ar.announcementEmptyTitle), findsOneWidget);
    await tester.tap(find.text(ar.announcementAdd));
    await _wait(tester);

    await tester.tap(find.text(ar.announcementSave));
    await _wait(tester);
    expect(server.saved, isNull, reason: 'a title is required');

    Finder field(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(field(ar.announcementTitleArabic), 'خصم الشتاء');
    await tester.enterText(
        field(ar.announcementImageLink), 'http://example.com/a.jpg');
    await tester.tap(find.text(ar.announcementSave));
    await _wait(tester);
    expect(find.text(ar.announcementLinkInvalid), findsOneWidget);

    await tester.ensureVisible(find.text(ar.announcementImagePick));
    await tester.tap(find.text(ar.announcementImagePick));
    await _wait(tester);
    // The upload replaces the link, so its error is gone.
    expect(field(ar.announcementImageLink), findsNothing);
    await tester.tap(find.text(ar.announcementSave));
    await _wait(tester);
    expect(server.saved?['title_ar'], 'خصم الشتاء');
    expect(server.saved?['image_url'], _Server.image);
    expect(server.saved?['target'], 'none');
    expect(server.saved?['is_active'], true);
    // The list was loaded again and shows it.
    expect(find.text('خصم الشتاء'), findsOneWidget);
    expect(find.text(ar.announcementStatusLive), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

class _Server implements HttpClientAdapter {
  static const image = '/api/announcements/images/x';
  Map<String, dynamic>? saved;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.method == 'POST' && options.data is! FormData) {
      saved = Map<String, dynamic>.from(options.data as Map);
    }
    return ResponseBody.fromString(
      jsonEncode({
        'image_url': image,
        'announcements': [
          if (saved != null) {...saved!, 'id': 1, 'status': 'live'},
        ],
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
