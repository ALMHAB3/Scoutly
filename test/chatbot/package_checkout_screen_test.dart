import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:scoutly/core/utils/price_format.dart';
import 'package:scoutly/features/chatbot/view_models/package_checkout_view_model.dart';
import 'package:scoutly/features/chatbot/views/package_checkout_screen.dart';
import 'package:scoutly/features/chatbot/views/package_confirmed_screen.dart';
import 'package:scoutly/global_widgets/ui/ui.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/l10n/app_localizations_en.dart';
import 'package:scoutly/models/travel_package_proposal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../nationality.dart';
import '../booking/fakes.dart';
import '../flight_booking/fakes.dart' show FakeFlightBookingRepository;
import 'fakes.dart';

void main() {
  final en = AppLocalizationsEn();
  late FakePackageRepository packages;
  late FakeFlightBookingRepository flights;
  late FakeCheckout checkout;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CurrencyService.instance.selectCode('USD');
    packages = FakePackageRepository();
    flights = FakeFlightBookingRepository();
    checkout = FakeCheckout();
  });

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> open(WidgetTester tester, TravelPackageProposal proposal,
      {Size size = const Size(600, 3600)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(CurrencyScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: PackageCheckoutScreen(
          proposal: proposal,
          checkout: checkout.call,
          create: (proposal) => PackageCheckoutViewModel(proposal,
              packages: packages, flights: flights),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// The button turns while the dialog is open, so nothing settles.
  Future<void> step(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> clearToast(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('asks again when a price changed, pays once and confirms',
      (tester) async {
    packages.quoted = ApiResult.success(const PackageOutcome(409, {
      'message': 'PACKAGE_PRICE_CHANGED',
      'total': 290.0,
      'items': [
        {'type': 'hotel', 'ref': 'H7', 'price': 290.0}
      ],
    }));
    await open(
        tester,
        package([packageItem('hotel', price: 268.8), packageItem('visa')],
            total: 268.8));
    expect(find.text('Salem'), findsNWidgets(2));
    await chooseNationality(tester, key('package-visa-nationality'),
        search: 'ital', iso: 'IT');

    await tester.tap(key('package-pay'));
    await step(tester);
    expect(find.text(en.packagePriceChangedTitle), findsOneWidget);
    expect(checkout.asked, isEmpty);
    await tester.tap(key('package-accept-new-price'));
    await tester.pumpAndSettle();

    expect(checkout.asked, ['290.0 USD ${en.packageCardTitle}']);
    expect(packages.confirmed!.proposal.total, 290);
    expect(
        (packages.confirmed!.toJson()['visa'] as Map)['nationality'], 'Italy');
    expect(find.byType(PackageConfirmedScreen), findsOneWidget);
    expect(find.text(en.packageStatusRequested), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Libya is a nationality of travelers, not of a visa applicant',
      (tester) async {
    await open(tester,
        package([packageItem('flight', price: 300), packageItem('visa')]));
    for (final (field, found) in [
      ('package-traveler-0-nationality', findsOneWidget),
      ('package-visa-nationality', findsNothing),
    ]) {
      await tester.ensureVisible(key(field));
      await tester.pumpAndSettle();
      await tester.tap(key(field));
      await tester.pumpAndSettle();
      await tester.enterText(key('country-search'), 'Libya');
      await tester.pumpAndSettle();
      expect(key('country-LY'), found, reason: field);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('every field is checked, also those out of sight',
      (tester) async {
    await open(
        tester,
        package([
          packageItem('flight', price: 300, passengers: 2),
          packageItem('visa'),
        ]),
        size: const Size(600, 500));
    await tester.ensureVisible(key('package-pay'));
    await tester.pumpAndSettle();
    await tester.tap(key('package-pay'));
    await tester.pumpAndSettle();
    expect(packages.calls, ['payment mode']);
    // Nationality and passport of two travelers, the name of the second,
    // their four dates and the nationality for the visa.
    expect(find.text(en.visaFieldRequired, skipOffstage: false),
        findsNWidgets(10));
  });

  testWidgets('a traveler is filled in, seated and booked', (tester) async {
    await open(tester, package([packageItem('flight', price: 300)]));
    await chooseNationality(tester, key('package-traveler-0-nationality'));
    await tester.enterText(key('package-traveler-0-passport'), 'x');
    await tester.tap(key('package-pay'));
    await tester.pumpAndSettle();
    expect(find.text(en.visaPassportInvalid), findsOneWidget);
    await tester.enterText(key('package-traveler-0-passport'), 'AB12345');
    for (final date in ['dob', 'expiry']) {
      await tester.tap(key('package-traveler-0-$date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
    await tester.tap(key('package-pay'));
    await step(tester);
    expect(find.text(en.packageSeatsMissing), findsOneWidget);
    await clearToast(tester);

    await tester.tap(key('seat-4A'));
    await tester.pumpAndSettle();
    expect(find.text(en.packageSeatFees), findsOneWidget);
    await tester.tap(key('package-pay'));
    await tester.pumpAndSettle();
    expect(checkout.asked, ['124.64 USD ${en.packageCardTitle}']);
    expect(find.byType(PackageConfirmedScreen), findsOneWidget);
  });

  testWidgets('tells why nothing was booked', (tester) async {
    await open(tester, package([packageItem('hotel', price: 268.8)]));
    packages.quoted = ApiResult.failure('Asleep');
    await tester.tap(key('package-pay'));
    await step(tester);
    expect(find.text('Asleep'), findsOneWidget);
    await clearToast(tester);

    packages.quoted = ApiResult.success(const PackageOutcome(200, {}));
    checkout.receipt = null;
    await tester.tap(key('package-pay'));
    await step(tester);
    expect(find.text(en.packagePaymentNotCompleted), findsOneWidget);
    await clearToast(tester);
    expect(tester.widget<AppButton>(key('package-pay')).onPressed, isNotNull);
  });

  testWidgets('says that payments are simulated', (tester) async {
    await open(tester, package([packageItem('hotel', price: 268.8)]));
    expect(find.text(en.packageSimulatedPayment), findsNothing);
    packages.livePayments.value = false;
    await tester.pump();
    expect(find.text(en.packageSimulatedPayment), findsOneWidget);
  });
}
