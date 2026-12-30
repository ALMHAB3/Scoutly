import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:libyan_payments_for_mypay/libyan_payments_for_mypay.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/constants/app_theme.dart';
import 'package:scoutly/core/services/kept_payments.dart';
import 'package:scoutly/features/payment/views/native_payment_screen.dart';
import 'package:scoutly/features/payment/views/start_payment.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:scoutly/models/payment_method_option.dart';
import 'package:scoutly/models/payment_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _checkout = {
  'session_id': 'mp_1',
  'flow': 'native',
  'checkout_url': 'https://mypay.ly/pay/v1/user/payment/preview/ABC',
  'amount': 160.01,
  'currency': 'LYD',
  'native': {
    'session_id': 'sess_1',
    'session_token': 'tok_1',
    'environment': 'sandbox',
    'gateway': 'sadad',
  },
};

class _Server implements HttpClientAdapter {
  final checkouts = <Map<String, dynamic>>[];

  /// What each status enquiry answers; the last one repeats.
  List<String> statuses = ['success'];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object body = {'methods': <Object>[]};
    if (options.path == '/payments/checkout') {
      checkouts.add(Map<String, dynamic>.from(options.data as Map));
      body = _checkout;
    } else if (options.path.startsWith('/payments/verify/')) {
      final status =
          statuses.length > 1 ? statuses.removeAt(0) : statuses.first;
      body = {
        'attempted': true,
        'attempt_id': 31,
        'status': status,
        'paid': status == 'success',
        'pending': status == 'pending',
      };
    }
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Server server;
  late List<PaymentSession> presented;
  var outcome = MyPaySessionStatus.paid;
  final kept = KeptPayments.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    kept.clear();
    server = _Server();
    presented = [];
    outcome = MyPaySessionStatus.paid;
    Session.instance.user = null;
    ApiClient.instance.httpClientAdapterForTesting = server;
    NativePaymentScreen.presenter = (context, session) async {
      presented.add(session);
      return MyPayCheckoutResult(status: outcome);
    };
  });
  tearDown(() {
    kept.clear();
    NativePaymentScreen.presenter = NativePaymentScreen.present;
  });

  Future<PaymentAttemptReceipt?> start(WidgetTester tester) async {
    PaymentAttemptReceipt? receipt;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => receipt = await startPayment(
              context,
              amount: 25,
              description: 'Hotel',
              reference: 'ref',
            ),
            child: const Text('pay'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('pay'));
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    return receipt;
  }

  test('a session without complete native details uses the hosted page', () {
    final session = PaymentSession.fromJson(_checkout);
    expect(session.flow, PaymentFlow.native);
    expect(session.native!.sessionId, 'sess_1');
    expect(session.native!.sessionToken, 'tok_1');
    expect(session.native!.sandbox, isTrue);
    expect(session.native!.gateway, 'sadad');
    for (final native in [
      null,
      {'session_id': 'sess_1', 'environment': 'sandbox', 'gateway': 'sadad'},
      {
        'session_id': 's',
        'session_token': 't',
        'environment': 'other',
        'gateway': 'sadad'
      },
    ]) {
      final hosted = PaymentSession.fromJson({..._checkout, 'native': native});
      expect(hosted.flow, PaymentFlow.redirect);
      expect(hosted.native, isNull);
    }
  });

  test('the methods that MyPay adds have names', () {
    expect(PaymentMethodOption.fromJson({'id': 'mobicash'})!.name(true),
        'موبي كاش');
    expect(PaymentMethodOption.fromJson({'id': 'sahary_pay'})!.name(true),
        'صحاري باي');
  });

  testWidgets('pays inside the app and trusts only the server', (tester) async {
    final receipt = await start(tester);
    expect(server.checkouts.single['native'], isTrue);
    expect(presented.single.native!.sessionId, 'sess_1');
    expect(receipt?.attemptId, 31);
  },
      variant: const TargetPlatformVariant(
          {TargetPlatform.android, TargetPlatform.iOS}));

  testWidgets('desktop keeps the hosted page', (tester) async {
    expect(NativePaymentScreen.supported, isFalse);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('the app claiming success is not a payment', (tester) async {
    server.statuses = ['failed'];
    expect(await start(tester), isNull);
    expect(kept.outcomeUnknown, isFalse);
  });

  testWidgets('waits for the server right after a payment', (tester) async {
    server.statuses = ['pending', 'pending', 'success'];
    expect((await start(tester))?.paid, isTrue);
  });

  testWidgets('a payment still being confirmed is not charged again',
      (tester) async {
    server.statuses = ['pending'];
    expect(await start(tester), isNull);
    expect(kept.outcomeUnknown, isTrue);
    expect(await start(tester), isNull);
    expect(kept.outcomeUnknown, isTrue);
    expect(server.checkouts, hasLength(1));

    server.statuses = ['success'];
    expect((await start(tester))?.attemptId, 31);
    expect(server.checkouts, hasLength(1));
  });

  for (final brightness in Brightness.values) {
    testWidgets('MyPay\'s own screens take a Sadad payment: $brightness',
        (tester) async {
      final requests = <http.Request>[];
      var step = 'select_gateway';
      final mypay = MockClient((request) async {
        requests.add(request);
        final body = request.body.isEmpty
            ? const <String, dynamic>{}
            : jsonDecode(request.body) as Map<String, dynamic>;
        step = switch (body) {
          {'payment_gateway': 'sadad'} => 'customer_mobile',
          {'action': 'start'} => 'confirm_otp',
          {'action': 'confirm'} => 'completed',
          _ => step,
        };
        return http.Response(
            jsonEncode({
              'data': {
                'session_id': 'sess_1',
                'status': step == 'completed' ? 'paid' : 'open',
                'next_step': step,
                'amount': '160.01',
                'currency': 'LYD',
              }
            }),
            200);
      });
      MyPayCheckoutResult? result;
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          theme: brightness == Brightness.dark
              ? AppTheme.darkTheme(isArabic: true)
              : AppTheme.lightTheme(isArabic: true),
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await NativePaymentScreen.present(
                  context, PaymentSession.fromJson(_checkout)),
              child: const Text('pay'),
            ),
          ),
        ));
        await tester.tap(find.text('pay'));
        await tester.pumpAndSettle();
        expect(find.text('160.01 LYD'), findsOneWidget);
        await tester.enterText(find.byType(TextField).at(0), '0912345678');
        await tester.enterText(find.byType(TextField).at(1), '1990');
        await tester.tap(find.text('ادفع الآن'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.enterText(find.byType(TextField).first, '111111');
        await tester.pump();
        await tester.tap(find.byType(FilledButton).first);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }, () => mypay);
      expect(result?.isSuccess, isTrue);
      expect(requests.map((r) => r.url.toString()).toSet(), {
        'https://mypay.ly/pay/sandbox/api/v1/checkout/sessions/sess_1',
        'https://mypay.ly/pay/sandbox/api/v1/checkout/sessions/sess_1/gateway',
        'https://mypay.ly/pay/sandbox/api/v1/checkout/sessions/sess_1/actions',
      });
      expect(
          requests.every((r) => r.headers['X-MyPay-Session-Token'] == 'tok_1'),
          isTrue);
      // The package disposes its code field's controller twice. Only debug
      // builds check that; anything else is a real failure.
      expect(tester.takeException().toString(),
          contains('TextEditingController was used after being disposed'));
    });
  }

  testWidgets('a cancelled payment can be started again', (tester) async {
    outcome = MyPaySessionStatus.cancelled;
    server.statuses = ['pending'];
    expect(await start(tester), isNull);
    expect(kept.outcomeUnknown, isFalse);
    await start(tester);
    expect(server.checkouts, hasLength(2));
  });
}
