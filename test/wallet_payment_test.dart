import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/global_widgets/wallet_payment_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:scoutly/models/payment_method_option.dart';
import 'package:scoutly/models/payment_session.dart';

/// The Scoutly API with real payments on (Plutu, Sadad by SMS code).
class _PlutuServer implements HttpClientAdapter {
  final requests = <String, Map<String, dynamic>>{};

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final body = options.data is Map
        ? Map<String, dynamic>.from(options.data as Map)
        : <String, dynamic>{};
    requests[options.path] = body;
    var status = 200;
    Object answer;
    if (options.path == '/payments/checkout') {
      answer = {
        'session_id': 'pl_0123456789abcdef0123456789abcdef',
        'flow': 'otp',
        'otp_length': 6,
        'amount': 160.0,
        'currency': 'LYD',
        'checkout_url': '',
      };
    } else if (body['code'] == '111111') {
      answer = {'attempt_id': 7, 'status': 'success', 'paid': true};
    } else {
      status = 422;
      answer = {'message': 'Invalid OTP', 'code': 'INVALID_OTP'};
    }
    return ResponseBody.fromString(jsonEncode(answer), status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('payment sessions and methods read the real-payment flow', () {
    final otp = PaymentSession.fromJson({
      'session_id': 'pl_x',
      'flow': 'otp',
      'otp_length': 4,
      'amount': 64.5,
      'currency': 'lyd',
    });
    expect(otp.flow, PaymentFlow.otp);
    expect(otp.otpLength, 4);
    expect(otp.amount, 64.5);
    expect(otp.currencyCode, 'LYD');
    expect(
        PaymentSession.fromJson({
          'session_id': 'pl_y',
          'flow': 'redirect',
          'checkout_url': 'https://pay.plutus.ly/x',
        }).flow,
        PaymentFlow.redirect);
    expect(
        PaymentSession.fromJson(
            {'session_id': 'mock_1', 'checkout_url': 'mock://checkout'}).flow,
        PaymentFlow.simulated);

    final sadad = PaymentMethodOption.fromJson(
        {'id': 'sadad', 'group': 'other', 'flow': 'otp', 'otp_length': 6})!;
    expect(sadad.usesOtp, isTrue);
    expect(sadad.needsBirthYear, isTrue);
    expect(PaymentMethodOption.fromJson({'id': 'card'})!.usesOtp, isFalse);

    expect(
        PaymentAttemptReceipt.fromJson(
            {'attempted': true, 'status': 'pending', 'paid': false}).pending,
        isTrue);
  });

  test('wallet numbers are checked like the gateway checks them', () {
    expect(normalizeLibyanMobile('+218 91 363 2323'), '0913632323');
    expect(isValidWalletMobile('sadad', '0913632323'), isTrue);
    // Sadad is Libyana only; Edfaali takes any Almadar prefix.
    expect(isValidWalletMobile('sadad', '0923632323'), isFalse);
    expect(isValidWalletMobile('edfaali', '0923632323'), isTrue);
    expect(isValidWalletMobile('edfaali', '0973632323'), isFalse);
  });

  test('bank card numbers are checked like DPAY checks them', () {
    expect(isValidBankWalletCard('yusr_pay', '331234567'), isTrue);
    expect(isValidBankWalletCard('yusr_pay', '33 1234 567'), isTrue);
    expect(isValidBankWalletCard('masrafi_pay', '111234567'), isTrue);
    expect(isValidBankWalletCard('masrafi_pay', '1234567'), isTrue);
    expect(isValidBankWalletCard('masrafi_pay', '1234567890'), isTrue);
    // A 9-digit card carries its bank's prefix: 33 NCB, 11 Jumhouria.
    expect(isValidBankWalletCard('masrafi_pay', '331234567'), isFalse);
    expect(isValidBankWalletCard('yusr_pay', '12345678'), isFalse);
    expect(isValidBankWalletCard('sadad', '1234567'), isFalse);
    expect(
        const PaymentMethodOption(
                id: 'yusr_pay', group: PaymentMethodGroup.other)
            .needsCardNumber,
        isTrue);
  });

  testWidgets('Yusr Pay: bank card number, then the bank code pays',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    ApiService.instance.init();
    final server = _PlutuServer();
    ApiService.instance.httpClientAdapterForTesting = server;
    PaymentAttemptReceipt? receipt;

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              receipt = await Navigator.push<PaymentAttemptReceipt>(
                context,
                MaterialPageRoute(
                  builder: (_) => const WalletPaymentScreen(
                    method: PaymentMethodOption(
                      id: 'yusr_pay',
                      group: PaymentMethodGroup.other,
                      flow: 'otp',
                      otpLength: 6,
                    ),
                    amount: 25,
                    currencyCode: 'USD',
                    description: 'Hotel in Tripoli',
                    referenceId: 'ZT-2',
                  ),
                ),
              );
            },
            child: const Text('Pay'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Pay'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wallet-mobile')), findsNothing);

    // A Jumhouria card is refused before reaching the server.
    await tester.enterText(
        find.byKey(const Key('wallet-card-number')), '111234567');
    await tester.tap(find.byKey(const Key('wallet-send-code')));
    await tester.pumpAndSettle();
    expect(server.requests, isEmpty);
    expect(find.text("This card number isn't valid for this bank"),
        findsOneWidget);

    await tester.enterText(
        find.byKey(const Key('wallet-card-number')), '331234567');
    await tester.tap(find.byKey(const Key('wallet-send-code')));
    await tester.pumpAndSettle();
    final checkout = server.requests['/payments/checkout']!;
    expect(checkout['payment_method'], 'yusr_pay');
    expect(checkout['card_number'], '331234567');
    expect(checkout.containsKey('mobile_number'), isFalse);
    expect(
        find.text(
            'Your bank sent a verification code by SMS to the phone registered with your card.'),
        findsOneWidget);

    await tester.enterText(find.byKey(const Key('wallet-otp')), '111111');
    await tester.tap(find.byKey(const Key('wallet-confirm')));
    await tester.pumpAndSettle();
    expect(receipt?.paid, isTrue);
  });

  testWidgets('Sadad: number and birth year, then the SMS code pays',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    ApiService.instance.init();
    final server = _PlutuServer();
    ApiService.instance.httpClientAdapterForTesting = server;
    PaymentAttemptReceipt? receipt;

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              receipt = await Navigator.push<PaymentAttemptReceipt>(
                context,
                MaterialPageRoute(
                  builder: (_) => const WalletPaymentScreen(
                    method: PaymentMethodOption(
                      id: 'sadad',
                      group: PaymentMethodGroup.other,
                      flow: 'otp',
                      otpLength: 6,
                    ),
                    amount: 25,
                    currencyCode: 'USD',
                    description: 'Hotel in Tripoli',
                    referenceId: 'ZT-1',
                  ),
                ),
              );
            },
            child: const Text('Pay'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Pay'));
    await tester.pumpAndSettle();

    // Invalid details never reach the server.
    await tester.enterText(
        find.byKey(const Key('wallet-mobile')), '0923632323');
    await tester.enterText(find.byKey(const Key('wallet-birth-year')), '1990');
    await tester.tap(find.byKey(const Key('wallet-send-code')));
    await tester.pumpAndSettle();
    expect(server.requests, isEmpty);
    expect(find.text("This mobile number isn't valid for this wallet"),
        findsOneWidget);

    await tester.enterText(
        find.byKey(const Key('wallet-mobile')), '+218 91 363 2323');
    await tester.tap(find.byKey(const Key('wallet-send-code')));
    await tester.pumpAndSettle();
    final checkout = server.requests['/payments/checkout']!;
    expect(checkout['payment_method'], 'sadad');
    expect(checkout['mobile_number'], '0913632323');
    expect(checkout['birth_year'], 1990);
    expect(find.text('We sent a 6-digit code to 0913632323.'), findsOneWidget);
    final charge =
        tester.widget<Text>(find.byKey(const Key('wallet-charge-amount')));
    expect(charge.data, contains('160'));
    expect(charge.data, contains('LYD'));

    await tester.enterText(find.byKey(const Key('wallet-otp')), '222222');
    await tester.tap(find.byKey(const Key('wallet-confirm')));
    await tester.pumpAndSettle();
    expect(receipt, isNull);
    expect(find.byKey(const Key('wallet-otp')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('wallet-otp')), '111111');
    await tester.tap(find.byKey(const Key('wallet-confirm')));
    await tester.pumpAndSettle();
    expect(
        server
            .requests['/payments/confirm/pl_0123456789abcdef0123456789abcdef'],
        {'code': '111111'});
    expect(receipt?.paid, isTrue);
    expect(receipt?.attemptId, 7);
  });
}
