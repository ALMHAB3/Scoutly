import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/admin/presentation/screens/admin_catalog_management.dart';
import 'package:scoutly/features/admin/presentation/screens/admin_offer_templates.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fifteen programs, complete, with a starting price and no rating',
      () async {
    final templates = await loadOfferTemplates();
    expect(templates, hasLength(15));
    expect({for (final t in templates) t.title}, hasLength(15));
    for (final t in templates) {
      expect(t.titleAr, isNotEmpty, reason: t.title);
      expect(t.descriptionAr, isNotEmpty, reason: t.title);
      expect(AirportOption.byCode(t.destinationCode), isNotNull,
          reason: t.title);
      expect(t.imageUrl, startsWith('https://'), reason: t.title);
      expect(t.hotelPricePerNight, greaterThan(0), reason: t.title);
      expect(t.flightPricePerPerson, 0, reason: t.title);
      expect(t.flightListingId, isNull, reason: t.title);
      expect(t.rating, 0, reason: t.title);
      expect(t.itinerary, isNotEmpty, reason: t.title);
      for (final stop in t.itinerary) {
        // The limits the server puts on a stop.
        expect(stop.day, inInclusiveRange(1, t.durationNights + 1));
        expect(stop.time, matches(r'^([01]\d|2[0-3]):[0-5]\d$'));
        expect(stop.durationMinutes, inInclusiveRange(5, 1440));
        expect(stop.description.length, lessThanOrEqualTo(500));
        expect(stop.descriptionAr.length, lessThanOrEqualTo(500));
      }
      for (var i = 1; i < t.itinerary.length; i++) {
        final previous = t.itinerary[i - 1];
        final stop = t.itinerary[i];
        if (stop.day != previous.day) continue;
        expect(
            stop.startMinutes,
            greaterThanOrEqualTo(
                previous.startMinutes + previous.durationMinutes),
            reason: '${t.title}: ${stop.name}');
      }
    }
  });

  testWidgets('a template becomes an offer with a flight and a discount',
      (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'admin'});
    SharedPreferences.setMockInitialValues({});
    final server = _Server();
    ApiService.instance.httpClientAdapterForTesting = server;
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home:
          Scaffold(body: AdminCatalogManagement(kind: AdminCatalogKind.offers)),
    ));
    await _wait(tester);
    await tester.tap(find.text('قوالب جاهزة'));
    await _wait(tester);
    await tester.tap(find.text('عطلة طرابلس القديمة'));
    await _wait(tester);

    final l10n = lookupAppLocalizations(const Locale('ar'));
    final save = find.text(l10n.partnerSave);
    final price = find.widgetWithText(TextFormField, l10n.adminHotelPriceNight);
    await tester.scrollUntilVisible(price, 200,
        scrollable: find
            .descendant(
                of: find.byType(Dialog), matching: find.byType(Scrollable))
            .first);
    expect(tester.widget<TextFormField>(price).controller?.text, '60.0');
    await tester.enterText(price, '40');
    final picker = find.byType(DropdownButtonFormField<FlightModel>);
    await tester.scrollUntilVisible(picker, 200,
        scrollable: find
            .descendant(
                of: find.byType(Dialog), matching: find.byType(Scrollable))
            .first);
    await tester.tap(picker);
    await _wait(tester);
    await tester.tap(find.textContaining('Test Air').last);
    await _wait(tester);
    // Flight 90 and two nights at 40: the price before must be above 170.
    final before = find.widgetWithText(TextFormField, l10n.adminOriginalPrice);
    await tester.scrollUntilVisible(before, 200,
        scrollable: find
            .descendant(
                of: find.byType(Dialog), matching: find.byType(Scrollable))
            .first);
    await tester.enterText(before, '170');
    await tester.tap(save);
    await _wait(tester);
    expect(find.text(l10n.adminOriginalPriceInvalid), findsOneWidget);
    expect(server.saved, isNull);
    await tester.enterText(before, '200');
    await tester.tap(save);
    await _wait(tester);

    expect(server.saved?['original_price_per_person'], 200);
    expect(server.saved?['title_ar'], 'عطلة طرابلس القديمة');
    expect(server.saved?['hotel_price_per_night'], 40);
    expect(server.saved?['flight_listing_id'], 5);
    expect(server.saved?['itinerary'], hasLength(8));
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
  Map<String, dynamic>? saved;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.method == 'POST') {
      saved = Map<String, dynamic>.from(options.data as Map);
    }
    return ResponseBody.fromString(
      jsonEncode({
        'offers': <Object>[],
        'flights': [
          {
            'id': 5,
            'partner_listing_id': 5,
            'airline': 'Test Air',
            'flight_number': 'TA 1',
            'origin_code': 'BEN',
            'destination_code': 'MJI',
            'economy_price': 90,
            'is_active': true,
          }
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
