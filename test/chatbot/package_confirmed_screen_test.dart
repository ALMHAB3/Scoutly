import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:scoutly/features/chatbot/view_models/package_confirmed_view_model.dart';
import 'package:scoutly/features/chatbot/views/package_confirmed_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/l10n/app_localizations_en.dart';
import 'package:scoutly/models/flight_checkout_passenger.dart';
import 'package:scoutly/models/package_booking.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

PackageReceipt _receipt() {
  final proposal = package([
    packageItem('flight', price: 300),
    packageItem('flight', price: 100, id: 8),
    packageItem('visa'),
  ]);
  return PackageReceipt.of(
    PackageBookingDraft(
      proposal: proposal,
      flights: [
        for (final item in proposal.flights)
          (
            item: item,
            seats: const ['1A'],
            travelers: const [FlightCheckoutPassenger(name: 'A', seat: '1A')],
          ),
      ],
      charge: (amount: 400, currency: 'USD'),
      language: 'en',
    ),
    const {
      'reference': 'PK-1',
      'bookings': [
        {'type': 'flight', 'reference': 'A', 'summary': 'out', 'price': 300},
        {'type': 'flight', 'reference': 'B', 'summary': 'back', 'price': 100},
        {'type': 'visa', 'reference': 'C', 'status': 'requested'},
      ],
    },
  );
}

void main() {
  final en = AppLocalizationsEn();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CurrencyService.instance.selectCode('USD');
  });

  testWidgets('lists every booking, with tickets for each flight',
      (tester) async {
    final packages = FakePackageRepository();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: PackageConfirmedScreen(
        receipt: _receipt(),
        create: () => PackageConfirmedViewModel(packages: packages),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text(en.packageReference('PK-1')), findsOneWidget);
    expect(find.text('out'), findsOneWidget);
    expect(find.text('back'), findsOneWidget);
    expect(find.text(en.packageDownloadTickets), findsNWidgets(2));
    await tester.scrollUntilVisible(find.text(en.packageStatusRequested), 200);
    expect(find.text(en.packageSimulatedPayment), findsNothing);
    packages.livePayments.value = false;
    await tester.pump();
    await tester.scrollUntilVisible(find.text(en.packageSimulatedPayment), 200);
    expect(tester.takeException(), isNull);
  });

  test('tickets are made one at a time and a failure is told', () async {
    final model = PackageConfirmedViewModel(packages: FakePackageRepository());
    addTearDown(model.dispose);
    var made = 0;
    final first = model.saveTickets(() async => made++);
    expect(model.isSaving, isTrue);
    await model.saveTickets(() async => made++);
    expect(await first, isTrue);
    expect(made, 1);
    expect(model.isSaving, isFalse);
    expect(await model.saveTickets(() async => throw StateError('x')), isFalse);
  });
}
