import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/payment/view_models/payment_wait_view_model.dart';
import 'package:scoutly/features/payment/views/payment_wait_screen.dart';
import 'package:scoutly/features/payment/views/simulated_payment_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/payment_session.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'fakes.dart';

class _Browser extends UrlLauncherPlatform {
  final opened = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add('$url ${options.webOnlyWindowName}');
    return true;
  }
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  /// Opens [page] on top of another one; what it pops with is in the list.
  Future<List<Object?>> open(WidgetTester tester, Widget page) async {
    final popped = <Object?>[];
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => popped.add(await Navigator.push<bool>(
              context, MaterialPageRoute(builder: (_) => page))),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return popped;
  }

  group('waiting for a payment in another tab', () {
    late FakePaymentsRepository payments;
    late _Browser browser;
    setUp(() {
      payments = FakePaymentsRepository()..statuses = [pending];
      UrlLauncherPlatform.instance = browser = _Browser();
    });

    Future<List<Object?>> wait(WidgetTester tester) => open(
          tester,
          PaymentWaitScreen(
            session: session(PaymentFlow.redirect),
            create: () => PaymentWaitViewModel('s1', payments: payments),
          ),
        );

    testWidgets('opens the page and closes once the server knows',
        (tester) async {
      final popped = await wait(tester);
      expect(browser.opened, ['https://pay.example.com/s1 _blank']);
      await tester.pump(const Duration(seconds: 3));
      expect(popped, isEmpty);

      payments.statuses = [paid];
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(popped, [true]);
    });

    testWidgets('says when the payment is not confirmed yet', (tester) async {
      final popped = await wait(tester);
      await tester.tap(find.text(l10n.paymentCheckAgain));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(l10n.paymentNotConfirmedYet), findsOneWidget);

      await tester.tap(find.text(l10n.paymentOpenPageAgain));
      expect(browser.opened, hasLength(2));

      payments.statuses = [failed];
      await tester.tap(find.text(l10n.paymentCheckAgain));
      await tester.pumpAndSettle();
      expect(popped, [false]);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  for (final (label, outcome) in [
    (l10n.simulateSuccessfulPayment, true),
    (l10n.simulateFailedPayment, false),
  ]) {
    testWidgets('the simulator closes with the chosen outcome: $outcome',
        (tester) async {
      final popped = await open(tester,
          const SimulatedPaymentScreen(amount: 120, currencyCode: 'USD'));
      await tester.tap(find.text(label));
      await tester.pump(const Duration(seconds: 1));
      expect(popped, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(popped, [outcome]);
    });
  }

  test('the address the gateway leaves for tells the outcome', () {
    const site = 'https://scoutly.example.com/api';
    expect(PaymentSession.outcomeOf('$site/payments/success?id=1'), isTrue);
    expect(PaymentSession.outcomeOf('$site/payments/cancel'), isFalse);
    expect(PaymentSession.outcomeOf('https://mypay.ly/pay/v1/otp'), isNull);
  });
}
