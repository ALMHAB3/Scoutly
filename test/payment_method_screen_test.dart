import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/payment/view_models/payment_methods_view_model.dart';
import 'package:scoutly/features/payment/views/payment_method_screen.dart';
import 'package:scoutly/features/payment/views/widgets/payment_method_logo.dart';
import 'package:scoutly/features/payment/views/widgets/payment_methods_card.dart';
import 'package:scoutly/global_widgets/ui/ui.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/payment_method_option.dart';

import 'payment/fakes.dart';

Widget _app(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

void main() {
  test('only known methods from the server are kept, with their group', () {
    expect(PaymentMethodOption.fromJson({'id': 'bitcoin', 'group': 'other'}),
        isNull);
    final sadad =
        PaymentMethodOption.fromJson({'id': 'SADAD', 'group': 'other'})!;
    expect(sadad.id, 'sadad');
    expect(sadad.group, PaymentMethodGroup.other);
    expect(sadad.name(true), 'سداد');
  });

  test('Yusr Pay and Masrafi Pay are known tiles; unknown ids are dropped', () {
    final yusr = PaymentMethodOption.fromJson(
        {'id': 'yusr_pay', 'group': 'wallets', 'available': false})!;
    expect(yusr.name(true), 'يسر باي');
    expect(yusr.available, isFalse);
    expect(PaymentMethodOption.fromJson({'id': 'masrafi_pay'})!.name(true),
        'مصرفي باي');
    expect(PaymentMethodOption.fromJson({'id': 'paypal'}), isNull);
    expect(PaymentMethodOption.fromJson({'id': 'sadad'})!.available, isTrue);
  });

  test('Sadad belongs to Almadar, Edfaali to the bank of commerce', () {
    final sadad = PaymentMethodOption.fromJson({'id': 'sadad'})!;
    expect(sadad.detail(true), 'محفظة المدار');
    expect(sadad.detail(false), 'Almadar mobile wallet');
    final edfaali = PaymentMethodOption.fromJson({'id': 'edfaali'})!;
    expect(edfaali.detail(true), 'مصرف التجارة والتنمية');
    expect(edfaali.detail(false), 'Bank of Commerce & Development');
  });

  testWidgets('every payment service shows its own logo', (tester) async {
    const ids = [
      'card',
      'tadawul',
      'sadad',
      'edfaali',
      'yusr_pay',
      'masrafi_pay',
      'sahary_pay',
      'mobicash',
    ];
    final pictures = <String>{};
    for (final id in ids) {
      final method = PaymentMethodOption.fromJson({'id': id})!;
      await tester.pumpWidget(_app(PaymentMethodLogo(method)));
      final image = tester.widget<Image>(find.byType(Image)).image;
      await tester.runAsync(
          () => precacheImage(image, tester.element(find.byType(Image))));
      expect(tester.takeException(), isNull, reason: id);
      pictures.add((image as AssetImage).assetName);
    }
    expect(pictures, hasLength(ids.length));
  });

  testWidgets('shows the four wallet tiles; only activated ones can be chosen',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    PaymentMethodOption? chosen;
    await tester.pumpWidget(_app(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              chosen = await PaymentMethodScreen.choose(
                context,
                methods: const [
                  PaymentMethodOption(
                      id: 'sadad', group: PaymentMethodGroup.wallets),
                  PaymentMethodOption(
                      id: 'edfaali', group: PaymentMethodGroup.wallets),
                  PaymentMethodOption(
                      id: 'yusr_pay',
                      group: PaymentMethodGroup.wallets,
                      available: false),
                  PaymentMethodOption(
                      id: 'masrafi_pay',
                      group: PaymentMethodGroup.wallets,
                      available: false),
                ],
                amount: 120,
                currencyCode: 'LYD',
                description: 'BMW X5',
              );
            },
            child: const Text('pay'),
          ),
        ),
      ),
      locale: const Locale('ar'),
    ));
    await tester.tap(find.text('pay'));
    await tester.pumpAndSettle();

    for (final name in ['سداد', 'ادفع لي', 'يسر باي', 'مصرفي باي']) {
      expect(
          find.descendant(of: find.byType(GridView), matching: find.text(name)),
          findsOneWidget);
    }
    expect(find.text('غير مفعّل بعد'), findsNWidgets(2));

    // A tile that isn't activated can't be picked.
    await tester.tap(find.byKey(const ValueKey('payment-method-yusr_pay')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('payment-method-edfaali')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('payment-method-continue')));
    await tester.pumpAndSettle();
    expect(chosen?.id, 'edfaali');
  });

  for (final locale in ['ar', 'en']) {
    testWidgets('the tiles fit a 320 px wide phone ($locale)', (tester) async {
      tester.view.physicalSize = const Size(640, 1136);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(
        const PaymentMethodScreen(
          methods: [
            PaymentMethodOption(id: 'sadad', group: PaymentMethodGroup.wallets),
            PaymentMethodOption(
                id: 'edfaali', group: PaymentMethodGroup.wallets),
            PaymentMethodOption(
                id: 'yusr_pay',
                group: PaymentMethodGroup.wallets,
                available: false),
            PaymentMethodOption(
                id: 'masrafi_pay',
                group: PaymentMethodGroup.wallets,
                available: false),
          ],
          amount: 120,
          currencyCode: 'LYD',
          description: 'Hotel',
        ),
        locale: Locale(locale),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('continue stays off while no tile is activated', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const PaymentMethodScreen(
      methods: [
        PaymentMethodOption(
            id: 'yusr_pay',
            group: PaymentMethodGroup.wallets,
            available: false),
      ],
      amount: 10,
      currencyCode: 'LYD',
      description: 'Taxi',
    )));
    await tester.pumpAndSettle();
    final button = tester.widget<AppButton>(
        find.byKey(const ValueKey('payment-method-continue')));
    expect(button.onPressed, isNull);
  });

  testWidgets(
      'booking card shows the bank card when the gateway has no methods',
      (tester) async {
    await tester.pumpWidget(_app(Scaffold(
      body: PaymentMethodsCard(
        title: 'Payment Method',
        cardTitle: 'Bank card',
        cardNote: 'Hosted page',
        secureNote: 'Secure',
        create: () => PaymentMethodsViewModel(
            payments: FakePaymentsRepository()..offered = const [])
          ..load(),
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Bank card'), findsOneWidget);
    expect(
        find.text("You'll choose how to pay on the next step."), findsNothing);
  });

  testWidgets('booking card lists the real methods when the gateway has them',
      (tester) async {
    await tester.pumpWidget(_app(Scaffold(
      body: PaymentMethodsCard(
        title: 'Payment Method',
        cardTitle: 'Bank card',
        cardNote: 'Hosted page',
        secureNote: 'Secure',
        create: () => PaymentMethodsViewModel(
            payments: FakePaymentsRepository()
              ..offered = const [
                PaymentMethodOption(
                    id: 'card', group: PaymentMethodGroup.cards),
                PaymentMethodOption(
                    id: 'masrafi_pay', group: PaymentMethodGroup.wallets),
              ])
          ..load(),
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Masrafi Pay'), findsOneWidget);
    expect(find.text("You'll choose how to pay on the next step."),
        findsOneWidget);
  });
}
