import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/booking/booking_repository.dart';
import 'package:scoutly/core/services/kept_payments.dart';
import 'package:scoutly/global_widgets/payment_checkout_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Server implements HttpClientAdapter {
  final calls = <String>[];
  bool offline = false;
  int bookingStatus = 500;
  String bookingMessage = 'Unable to create booking';

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add('${options.method} ${options.path}');
    if (offline) {
      throw DioException.connectionError(
          requestOptions: options, reason: 'offline');
    }
    if (options.path == '/bookings') {
      return _json(bookingStatus, {
        'message': bookingMessage,
        'booking': {
          'id': 1,
          'type': 'hotel',
          'title': 'Hotel',
          'date': '2035-01-01T00:00:00Z',
        },
      });
    }
    return _json(200, {
      'attempted': true,
      'attempt_id': 31,
      'paid': true,
      'status': 'success',
    });
  }

  ResponseBody _json(int status, Object body) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Server server;
  final kept = KeptPayments.instance;
  final key = KeptPayments.keyFor(
      account: null, description: 'Hotel', amount: 120, currency: 'LYD');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    kept.clear();
    server = _Server();
    Session.instance.user = null;
    ApiClient.instance.httpClientAdapterForTesting = server;
  });
  tearDown(kept.clear);

  Future<PaymentAttemptReceipt?> start(WidgetTester tester) async {
    PaymentAttemptReceipt? receipt;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
          body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => receipt = await PaymentCheckoutScreen.start(
            context,
            amountUsd: 120,
            currencyCode: 'LYD',
            description: 'Hotel',
            referenceId: 'second-try',
          ),
          child: const Text('pay'),
        ),
      )),
    ));
    await tester.tap(find.text('pay'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    return receipt;
  }

  testWidgets('a payment whose booking failed is used again', (tester) async {
    kept.paid(key, 31);
    final receipt = await start(tester);
    expect(receipt?.paid, isTrue);
    expect(receipt?.attemptId, 31);
    expect(server.calls, isEmpty);
  });

  testWidgets('an unanswered payment is checked before charging again',
      (tester) async {
    kept.opened(key, 'session-1');
    final receipt = await start(tester);
    expect(receipt?.attemptId, 31);
    expect(server.calls, ['GET /payments/verify/session-1']);
  });

  testWidgets('without an answer nothing is charged and it says so',
      (tester) async {
    kept.opened(key, 'session-1');
    server.offline = true;
    expect(await start(tester), isNull);
    expect(server.calls.toSet(), {'GET /payments/verify/session-1'});
    expect(kept.openSession(key), 'session-1');
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(PaymentCheckoutScreen.unpaidMessage(l10n), l10n.paymentUnconfirmed);
  });

  test('a payment is kept until its booking is made', () async {
    final booking = BookingModel(
      id: '1',
      type: BookingType.hotel,
      title: 'Hotel',
      subtitle: '',
      date: DateTime(2035),
      refCode: 'R',
      status: 'upcoming',
    );
    Future<bool> book() async =>
        (await const BookingRepository().create(booking, paymentAttemptId: 31))
            .isSuccess;
    kept.paid(key, 31);
    expect(await book(), isFalse);
    expect(kept.paidAttempt(key), 31);

    server.bookingStatus = 201;
    expect(await book(), isTrue);
    expect(kept.paidAttempt(key), isNull);

    // The first answer was lost, but the booking had been made.
    kept.paid(key, 31);
    server
      ..bookingStatus = 409
      ..bookingMessage = 'Payment attempt is already linked';
    expect(await book(), isFalse);
    expect(kept.paidAttempt(key), isNull);
  });
}
