import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/core/services/kept_payments.dart';
import 'package:scoutly/features/requests/presentation/screens/admin_requests_screen.dart';
import 'package:scoutly/features/requests/presentation/screens/trip_request_screens.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final ar = lookupAppLocalizations(const Locale('ar'));
  const button = ValueKey('trip-request-pay-7');

  Future<_Server> open(WidgetTester tester, Widget screen,
      {required Map<String, Object?> request, bool paidBefore = false}) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    KeptPayments.instance.clear();
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'a'});
    SharedPreferences.setMockInitialValues({});
    final server = _Server(request, paidBefore: paidBefore);
    ApiService.instance.httpClientAdapterForTesting = server;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: screen,
    ));
    await _wait(tester);
    return server;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox.shrink());
  }

  testWidgets('an approved request is paid from the list', (tester) async {
    final server = await open(tester, const MyTripRequestsScreen(),
        request: {'status': 'approved', 'payable': true});
    expect(find.text(ar.tripRequestPayNow), findsOneWidget);
    await tester.tap(find.byKey(button));
    await _wait(tester);
    await tester.tap(find.text(ar.simulateSuccessfulPayment));
    await _wait(tester);

    expect(server.checkout?['trip_request_id'], 7);
    expect(server.checkout?['amount'], 400);
    expect(server.pays, [
      <String, Object?>{},
      {'payment_attempt_id': 31}
    ]);
    expect(find.byKey(button), findsNothing);
    expect(find.text(ar.tripRequestPaid), findsOneWidget);
    expect(find.textContaining(ar.taxiPaidLabel, findRichText: true),
        findsOneWidget);
    await close(tester);
  });

  testWidgets('a payment the server already has is not asked for again',
      (tester) async {
    final server = await open(tester, const MyTripRequestsScreen(),
        request: {'status': 'approved', 'payable': true}, paidBefore: true);
    await tester.tap(find.byKey(button));
    await _wait(tester);
    expect(server.checkout, isNull);
    expect(find.text(ar.tripRequestPaid), findsOneWidget);
    await close(tester);
  });

  testWidgets('a failed payment leaves the button and pays nothing',
      (tester) async {
    final server = await open(tester, const MyTripRequestsScreen(),
        request: {'status': 'approved', 'payable': true});
    await tester.tap(find.byKey(button));
    await _wait(tester);
    await tester.tap(find.text(ar.simulateFailedPayment));
    await _wait(tester);
    expect(server.pays, [<String, Object?>{}]);
    expect(find.byKey(button), findsOneWidget);
    await close(tester);
  });

  for (final status in ['pending', 'rejected', 'approved']) {
    testWidgets('a request that is $status but not payable has no button',
        (tester) async {
      await open(tester, const MyTripRequestsScreen(),
          request: {'status': status, 'payable': false});
      expect(find.text(ar.tripRequestPayNow), findsNothing);
      await close(tester);
    });
  }

  testWidgets('the admin sees that it was paid and cannot pay it',
      (tester) async {
    await open(tester, const AdminRequestsScreen(), request: {
      'status': 'approved',
      'payable': false,
      'paid_at': '2026-12-29T10:00:00Z',
      'paid_amount': 2560,
      'paid_currency': 'LYD',
    });
    expect(find.text(ar.tripRequestPaid), findsOneWidget);
    expect(find.textContaining('2,560', findRichText: true), findsOneWidget);
    expect(find.byKey(button), findsNothing);
    await close(tester);
  });
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 300));
  }
}

class _Server implements HttpClientAdapter {
  _Server(this.request, {required this.paidBefore});

  final Map<String, Object?> request;
  final bool paidBefore;
  final pays = <Object?>[];
  Map<String, dynamic>? checkout;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final Object answer;
    if (options.path == '/trip-requests/7/pay') {
      pays.add(options.data);
      final paid = paidBefore || (options.data as Map).isNotEmpty;
      if (paid) {
        request.addAll({
          'payable': false,
          'paid_at': '2026-12-29T10:00:00Z',
          'paid_amount': 400,
          'paid_currency': 'USD',
        });
      }
      answer = {'paid': paid};
    } else if (options.path == '/payments/checkout') {
      checkout = Map<String, dynamic>.from(options.data as Map);
      answer = {
        'session_id': 'mock_1',
        'checkout_url': 'mock://checkout',
        'flow': 'simulated',
      };
    } else if (options.path.startsWith('/payments/verify/')) {
      final paid = (options.data as Map)['paid'] == true;
      answer = {
        'attempt_id': 31,
        'paid': paid,
        'status': paid ? 'success' : 'failed',
      };
    } else if (options.path.endsWith('/trip-requests')) {
      answer = {
        'requests': [
          {
            'id': 7,
            'offer_title': 'Ghadames',
            'offer_title_ar': 'عطلة غدامس',
            'price_per_person': 200.00,
            'duration_nights': 2,
            'start_date': '2027-01-20',
            'travelers': 2,
            'phone': '+218911234567',
            ...request,
          }
        ],
      };
    } else {
      answer = {'methods': <Object>[], 'requests': <Object>[]};
    }
    return ResponseBody.fromString(jsonEncode(answer), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}
