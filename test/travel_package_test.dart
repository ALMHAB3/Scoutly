import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:scoutly/core/utils/price_format.dart';
import 'package:scoutly/features/chatbot/logic/chatbot_controller.dart';
import 'package:scoutly/features/chatbot/presentation/screens/package_checkout_screen.dart';
import 'package:scoutly/features/chatbot/presentation/screens/package_confirmed_screen.dart';
import 'package:scoutly/features/chatbot/presentation/widgets/package_card.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/flight_seat_map.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:scoutly/models/travel_package_proposal.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime.utc(2026, 12, 1, 10);

Map<String, dynamic> _item(String type, {num? price}) => {
      'type': type,
      if (type != 'visa') 'ref': type[0].toUpperCase() + '1',
      'summary': '$type summary',
      'price': price,
      'details': switch (type) {
        'flight' => {
            'listing_id': 7,
            'seat_class': 'economy',
            'passengers': 1,
            'origin_code': 'MJI',
            'destination_code': 'BEN',
            'departure_time': '2026-12-11T08:00:00',
            'arrival_time': '2026-12-11T09:05:00',
          },
        'hotel' => {'listing_id': 11, 'check_in': '2026-12-11', 'check_out': '2026-12-13'},
        'car' => {'listing_id': 21, 'pickup_date': '2026-12-11', 'dropoff_date': '2026-12-13'},
        _ => {'country': 'LY'},
      },
    };

Map<String, dynamic> _package(List<Map<String, dynamic>> items,
        {double total = 100, DateTime? expires}) =>
    {
      'package_id': '6b0f3c7e-1f1e-4a51-9a4e-0d6b7f1d2c3a',
      'currency': 'USD',
      'items': items,
      'total': total,
      'travelers': 1,
      'expires_at': (expires ?? _now.add(const Duration(minutes: 30)))
          .toIso8601String(),
    };

Widget _app(Widget child) => CurrencyScope(
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CurrencyService.instance.selectCode('USD');
  });

  test('ChatMessage keeps old saved messages and round-trips a package', () {
    final old = ChatMessage.fromJson({
      'text': 'Hello',
      'is_user': false,
      'timestamp': '2026-11-01T10:00:00.000',
      'is_itinerary': false,
      'itinerary_data': null,
      'is_saved_itinerary': false,
    });
    expect(old.packageData, isNull);
    expect(old.travelPackage, isNull);
    expect(old.toJson().containsKey('package_data'), isFalse);

    final withPackage = ChatMessage(
      text: 'Is this right?',
      isUser: false,
      timestamp: _now,
      packageData: _package([_item('hotel', price: 268.8)], total: 268.8),
    );
    final restored = ChatMessage.fromJson(withPackage.toJson());
    expect(restored.travelPackage!.items.single.type, 'hotel');
    expect(restored.travelPackage!.total, 268.8);
  });

  test('broken package payloads are ignored', () {
    expect(TravelPackageProposal.tryParse({'items': []}), isNull);
    expect(TravelPackageProposal.tryParse(_package([])), isNull);
    expect(TravelPackageProposal.tryParse('nope'), isNull);
  });

  for (final (name, items) in [
    ('flight only', [_item('flight', price: 321.12)]),
    ('hotel only', [_item('hotel', price: 268.8)]),
    ('full trip', [
      _item('flight', price: 321.12),
      _item('hotel', price: 268.8),
      _item('car', price: 134),
      _item('visa'),
    ]),
  ]) {
    testWidgets('package card shows exactly the chosen services: $name',
        (tester) async {
      var confirmed = 0;
      var changed = 0;
      await tester.pumpWidget(_app(PackageCard(
        proposal: TravelPackageProposal.tryParse(_package(items))!,
        clock: () => _now,
        onConfirm: () => confirmed++,
        onChange: () => changed++,
      )));
      for (final type in ['flight', 'hotel', 'car', 'visa']) {
        final included = items.any((item) => item['type'] == type);
        expect(find.byKey(ValueKey('package-item-$type')),
            included ? findsOneWidget : findsNothing,
            reason: '$name / $type');
      }
      if (items.any((item) => item['type'] == 'visa')) {
        expect(find.text('Price set by the partner'), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('package-confirm')));
      await tester.tap(find.byKey(const ValueKey('package-change')));
      expect(confirmed, 1);
      expect(changed, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('expired prices disable Confirm and offer a refresh',
      (tester) async {
    var confirmed = 0;
    var refreshed = 0;
    await tester.pumpWidget(_app(PackageCard(
      proposal: TravelPackageProposal.tryParse(_package(
          [_item('hotel', price: 268.8)],
          expires: _now.subtract(const Duration(minutes: 1))))!,
      clock: () => _now,
      onConfirm: () => confirmed++,
      onChange: () {},
      onRefresh: () => refreshed++,
    )));
    expect(find.byKey(const ValueKey('package-expired')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('package-confirm')));
    await tester.tap(find.byKey(const ValueKey('package-refresh')));
    expect(confirmed, 0);
    expect(refreshed, 1);
  });

  testWidgets('arabic card renders right to left', (tester) async {
    await tester.pumpWidget(CurrencyScope(
      child: MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PackageCard(
            proposal: TravelPackageProposal.tryParse(
                _package([_item('hotel', price: 268.8), _item('visa')]))!,
            clock: () => _now,
            onConfirm: () {},
            onChange: () {},
          ),
        ),
      ),
    ));
    expect(find.text('باقتك السياحية'), findsOneWidget);
    expect(find.text('السعر يحدده الشريك'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('باقتك السياحية'))),
      TextDirection.rtl,
    );
  });

  testWidgets('checkout asks again when a price changed, pays once, confirms',
      (tester) async {
    tester.view.physicalSize = const Size(420, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final proposal = TravelPackageProposal.tryParse(_package(
        [_item('hotel', price: 268.8), _item('visa')],
        total: 268.8))!;
    final payments = <double>[];
    Map<String, dynamic>? confirmBody;
    await tester.pumpWidget(CurrencyScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: PackageCheckoutScreen(
          proposal: proposal,
          seatMapLoader: (_) async => ApiResult<FlightSeatMap>.failure('none'),
          seatReserver: (_, __) async => ApiResult.success(<String>{}),
          quoter: (_) async => ApiResult.success(const PackageOutcome(409, {
                'message': 'PACKAGE_PRICE_CHANGED',
                'total': 290.0,
                'items': [
                  {'type': 'hotel', 'ref': 'H1', 'price': 290.0}
                ],
              })),
          payer: (context,
                  {required amount,
                  required currency,
                  required description,
                  required reference}) async {
            payments.add(amount);
            return const PaymentAttemptReceipt(
                attemptId: 5, paid: true, status: 'success');
          },
          confirmer: (body) async {
            confirmBody = body;
            return ApiResult.success(const PackageOutcome(201, {
              'reference': 'PK-1',
              'total': 290.0,
              'bookings': [
                {'type': 'hotel', 'summary': 'hotel summary', 'reference': 'PK-1-1', 'price': 290.0},
                {'type': 'visa', 'summary': 'visa', 'reference': 'PK-1-VISA', 'status': 'requested', 'price': null},
              ],
            }));
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('package-contact-name')), 'Maria Rossi');
    await tester.enterText(
        find.byKey(const ValueKey('package-contact-email')), 'maria@example.com');
    await tester.enterText(
        find.byKey(const ValueKey('package-contact-phone')), '+39 333 1234567');
    await tester.enterText(
        find.byKey(const ValueKey('package-visa-name')), 'Maria Rossi');
    await tester.enterText(
        find.byKey(const ValueKey('package-visa-nationality')), 'Italy');

    await tester.tap(find.byKey(const ValueKey('package-pay')));
    // The pay button keeps its loading spinner while the dialog is open.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Prices changed'), findsOneWidget);
    expect(payments, isEmpty); // nothing charged before the user agrees
    await tester.tap(find.byKey(const ValueKey('package-accept-new-price')));
    await tester.pumpAndSettle();

    expect(payments, [290.0]);
    expect(confirmBody!['payment_attempt_id'], 5);
    expect((confirmBody!['package'] as Map)['total'], 290.0);
    expect((confirmBody!['visa'] as Map)['nationality'], 'Italy');
    expect(find.byType(PackageConfirmedScreen), findsOneWidget);
    expect(find.text('Requested'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
