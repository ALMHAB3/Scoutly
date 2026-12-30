import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/features/requests/views/admin_requests_screen.dart';
import 'package:scoutly/features/requests/views/passport_form_screen.dart';
import 'package:scoutly/features/requests/views/passport_screen.dart';
import 'package:scoutly/features/requests/views/widgets/trip_request_card.dart';
import 'package:scoutly/features/trips/views/package_detail_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/customer_request.dart';
import 'package:scoutly/models/travel_package_model.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final ar = lookupAppLocalizations(const Locale('ar'));
  late _Server server;

  Future<void> open(WidgetTester tester, Widget screen,
      {Size size = const Size(400, 1400)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'a'});
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    Session.instance.user =
        const UserModel(id: 1, name: 'سالم', email: 'a@example.com', phone: '');
    addTearDown(() => Session.instance.user = null);
    ApiClient.instance.httpClientAdapterForTesting = server;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: screen,
    ));
    await _wait(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox.shrink());
  }

  for (final planned in [false, true]) {
    for (final flight in [false, true]) {
      testWidgets(
          'an offer ${flight ? 'with' : 'without'} a flight goes to the admin'
          '${planned ? ' beside its day plan' : ''}', (tester) async {
        await open(
          tester,
          PackageDetailScreen(
            package: TravelPackage.fromJson({
              'id': 'tripoli-week',
              'title': 'Tripoli week',
              'badge': 'Estimated · تقديري',
              'price_per_person': 500,
              if (flight) 'flight_listing_id': 5,
              if (flight)
                'flight': {'id': 'partner-5', 'price': 500, 'active': true},
              if (planned)
                'itinerary': [
                  {'day': 1, 'time': '09:00', 'name': 'Old city'}
                ],
            }),
          ),
        );
        expect(find.byKey(const ValueKey('offer-request')), findsOneWidget);
        expect(find.byKey(const ValueKey('offer-book')), findsNothing);
        expect(find.textContaining('تقدير'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('offer-request')));
        await _wait(tester);
        expect(find.text(ar.tripRequestNoPassport), findsOneWidget);
        await close(tester);
      });
    }
  }

  testWidgets('a trip without a flight is requested without a passport',
      (tester) async {
    await open(
      tester,
      PackageDetailScreen(
        package: TravelPackage.fromJson({
          'id': 'ghadames',
          'title': 'Ghadames',
          'title_ar': 'عطلة غدامس',
          'hotel_price_per_night': 100,
          'duration_nights': 2,
          'original_price_per_person': 250,
        }),
      ),
    );
    expect(find.text(ar.offerDiscount(20)), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('offer-request')));
    await _wait(tester);
    expect(find.text(ar.tripRequestPayLater), findsOneWidget);
    expect(find.text('\$200.00'), findsOneWidget);

    final send = find.byKey(const ValueKey('trip-request-send'));
    await tester.tap(send);
    await _wait(tester);
    expect(find.text(ar.visaFieldRequired), findsOneWidget);
    expect(server.sent, isEmpty);

    await tester.tap(find.byKey(const ValueKey('trip-request-date')));
    await _wait(tester);
    await tester.tap(find.text('حسنًا'));
    await _wait(tester);
    await tester.enterText(
        find.byKey(const ValueKey('trip-request-phone')), '0911234567');
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    expect(find.text('\$400.00'), findsOneWidget, reason: 'for two people');
    await tester.tap(send);
    await _wait(tester);
    expect(find.text(ar.tripRequestSent), findsOneWidget);
    final body = server.sent['POST /trip-requests'] as Map;
    expect(body['offer_id'], 'ghadames');
    expect(body['travelers'], 2);
    expect(body['start_date'], matches(r'^\d{4}-\d{2}-\d{2}$'));
    await close(tester);
  });

  testWidgets('a rejected passport shows why and is sent again corrected',
      (tester) async {
    await open(tester, const PassportScreen());
    expect(
        find.text(ar.visaRejectedReason('الصورة غير واضحة')), findsOneWidget);
    await tester.tap(find.text(ar.passportFix));
    await _wait(tester);
    // What was sent before is filled in; only the mistake is corrected.
    final number = find.widgetWithText(TextFormField, ar.visaPassportNumber);
    expect(tester.widget<TextFormField>(number).controller?.text, 'AB123');
    await tester.enterText(number, 'AB999');
    await tester.tap(find.byKey(const ValueKey('passport-send')));
    await _wait(tester);
    final fields = Map.fromEntries(
        (server.sent['POST /passport-requests'] as FormData).fields);
    expect(fields['passport_number'], 'AB999');
    expect(fields['date_of_birth'], '1990-04-12');
    expect(find.byType(PassportFormScreen), findsNothing);
    await close(tester);
  });

  testWidgets('the admin approves a trip whose customer has no passport',
      (tester) async {
    await open(tester, const AdminRequestsScreen());
    expect(find.textContaining(ar.requestPassportNone, findRichText: true),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('approve-7')));
    await _wait(tester);
    expect(server.sent.keys, ['POST /admin/trip-requests/7/approve']);
    await close(tester);
  });

  testWidgets('a passport is only rejected with a written reason',
      (tester) async {
    await open(tester, const AdminRequestsScreen());
    await tester.tap(find.text(ar.adminRequestsPassports));
    await tester.pumpAndSettle();
    await _wait(tester);
    await tester.tap(find.byKey(const ValueKey('reject-3')));
    await _wait(tester);
    final confirm = find.byKey(const ValueKey('reject-confirm'));
    await tester.tap(confirm);
    await _wait(tester);
    expect(find.text(ar.requestReasonRequired), findsOneWidget);
    expect(server.sent, isEmpty);
    await tester.enterText(
        find.byKey(const ValueKey('reject-reason')), 'الاسم غير مطابق');
    await tester.tap(confirm);
    await _wait(tester);
    expect(server.sent['POST /admin/passport-requests/3/reject'],
        {'note': 'الاسم غير مطابق'});
    await close(tester);
  });

  testWidgets('cards fit a small phone with large text', (tester) async {
    await open(
      tester,
      MediaQuery(
        data: const MediaQueryData(
            size: Size(320, 700), textScaler: TextScaler.linear(1.8)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: TripRequestCard(
                request: TripRequest.fromJson(_trip('approved'))),
          ),
        ),
      ),
      size: const Size(320, 700),
    );
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Map<String, dynamic> _trip(String status) => {
      'id': 7,
      'offer_title': 'Ghadames',
      'offer_title_ar': 'عطلة غدامس في المدينة القديمة',
      'price_per_person': 200.00,
      'duration_nights': 2,
      'start_date': '2027-01-20',
      'travelers': 2,
      'phone': '+218911234567',
      'status': status,
      'customer_name': 'سالم',
      'customer_email': 'salem@example.com',
      'passport_status': 'none',
    };

class _Server implements HttpClientAdapter {
  final Map<String, Object?> sent = {};

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.method == 'POST') sent['POST ${options.path}'] = options.data;
    final passport = {
      'id': 3,
      'full_name': 'سالم',
      'nationality': 'ليبيا',
      'passport_number': 'AB123',
      'date_of_birth': '1990-04-12',
      'passport_expiry': '2030-01-01',
      'has_photo': true,
    };
    return ResponseBody.fromString(
      jsonEncode({
        'requests': switch (options.path) {
          '/passport-requests' => [
              {
                ...passport,
                'status': 'rejected',
                'review_note': 'الصورة غير واضحة',
              }
            ],
          '/admin/passport-requests' => [
              {...passport, 'status': 'pending'}
            ],
          '/admin/trip-requests' => [_trip('pending')],
          _ => <Object>[],
        },
        'applications': <Object>[],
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
