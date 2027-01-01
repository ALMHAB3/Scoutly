import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/constants/app_colors.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/global_widgets/nationality_field.dart';
import 'package:scoutly/global_widgets/ui/ui.dart';
import 'package:scoutly/features/flight_booking/views/flight_details_screen.dart';
import 'package:scoutly/features/flight_booking/views/widgets/flight_seat_map_view.dart';
import 'package:scoutly/features/flight_booking/views/widgets/flight_seat_widgets.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/flight_seat_map.dart';
import 'package:scoutly/models/passport_profile.dart';

import '../nationality.dart';
import 'details_page.dart';
import 'fakes.dart';

FlightModel _partnerFlight() => FlightModel(
      id: '81',
      partnerListingId: 81,
      airline: 'Scoutly Air',
      airlineCode: 'ZT',
      flightNumber: 'ZT 482',
      originCode: 'MRA',
      originCity: 'Misrata',
      destinationCode: 'MJI',
      destinationCity: 'Tripoli',
      departureTime: DateTime(2027, 9, 5, 6, 14),
      arrivalTime: DateTime(2027, 9, 5, 7, 3),
      durationMinutes: 49,
      isDirect: true,
      stops: 0,
      economyPrice: 138,
      seatsAvailable: 24,
      aircraftName: 'Airbus A320',
    );

FlightSeatMap _map({Set<String>? occupied}) => FlightSeatMap(
      rowCount: 18,
      seatLetters: const ['A', 'B', 'C', 'D', 'E', 'F'],
      extraLegroomRows: const {14},
      occupiedSeats: occupied ?? const {'12B', '14C', '15D'},
      fares: const [
        FlightSeatFare(
          id: 'economy',
          label: 'Economy',
          price: 138,
          availableSeats: 25,
          sharedInventory: false,
        ),
        FlightSeatFare(
          id: 'business',
          label: 'Business',
          price: 331,
          availableSeats: 30,
          sharedInventory: true,
        ),
      ],
      cabins: const [
        FlightSeatCabin(
          id: 'aft',
          name: 'Cabin 1',
          rows: [12, 13],
          totalSeats: 12,
          availableSeats: 5,
        ),
        FlightSeatCabin(
          id: 'forward',
          name: 'Forward cabin',
          rows: [14, 15],
          totalSeats: 6,
          availableSeats: 4,
        ),
      ],
      extraLegroomFee: 22,
      taxRate: .12,
      bookingFee: 8,
      extras: const {'extra_baggage': 18, 'flexible_ticket': 12},
    );

String _footerTotal(WidgetTester tester) {
  final footer = find.byKey(const ValueKey('trip-details-footer'));
  return tester
      .widgetList<Text>(
          find.descendant(of: footer, matching: find.byType(Text)))
      .first
      .data!;
}

Future<void> _tapSeat(WidgetTester tester, String seat) async {
  final finder = find.byKey(ValueKey('seat-$seat'));
  await tester.scrollUntilVisible(
    finder,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapContinue(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(AppButton, 'Continue'));
  await tester.pumpAndSettle();
}

/// Until the message at the bottom is gone.
Future<void> _waitForMessage(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => setProfileCurrency('USD'));

  testWidgets('optional flight extras use Arabic labels in Arabic locale',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: FlightExtrasPanel(
          extras: const {'extra_baggage': 18, 'flexible_ticket': 12},
          selectedExtras: const {},
          enabled: true,
          onChanged: (_, __) {},
        ),
      ),
    ));

    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();

    expect(find.text('أمتعة إضافية'), findsOneWidget);
    expect(find.text('تذكرة مرنة'), findsOneWidget);
  });

  testWidgets(
      'one screen: summary once, fare cards with ✓, travelers, deck, 2 steps',
      (tester) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(detailsPage(
      _partnerFlight(),
      seats: () async => ApiResult.success(_map()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Trip Details'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(find.text('Pay'), findsOneWidget);
    expect(find.text('Fare'), findsNothing);
    expect(find.text('Passengers'), findsNothing);
    // Route summary appears once (no duplicate line at the bottom).
    expect(find.text('MRA  →  MJI'), findsOneWidget);
    // Economy is a single selectable fare card (no separate "Fare price").
    expect(find.text('Economy'), findsOneWidget);
    expect(find.text('Fare price'), findsNothing);
    expect(find.text('Business'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('Compare in'), findsNothing);
    expect(find.text('Who’s flying?'), findsOneWidget);
    expect(find.byType(FlightSeatMapView), findsOneWidget);
    expect(find.byType(FlightSeatLegend), findsOneWidget);
    // 1 adult economy: 138 × 1.12 + 8 = 162.56 USD
    expect(_footerTotal(tester), '\$162.56');
    expect(find.text('Economy · 1 traveler · total'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('counters drive traveler forms and the live total',
      (tester) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(detailsPage(
      _partnerFlight(),
      seats: () async => ApiResult.success(_map()),
    ));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextFormField, 'Full name as shown on passport'),
        findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Adults +'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Children +'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'Full name as shown on passport'),
        findsNWidgets(3));
    expect(find.text('Traveler 3 · Child'), findsOneWidget);
    // 3 seated × 138 × 1.12 + 8 = 471.68
    expect(_footerTotal(tester), '\$471.68');

    await tester.tap(find.byKey(const ValueKey('fare-business')));
    await tester.pumpAndSettle();
    // 3 × 331 × 1.12 + 8 = 1,120.16
    expect(_footerTotal(tester), '\$1,120.16');

    // Infant: a traveler without a seat or fare.
    await tester.tap(find.bySemanticsLabel('Infants +'));
    await tester.pumpAndSettle();
    expect(find.text('Traveler 4 · Infant'), findsOneWidget);
    expect(find.text('Business · 4 travelers · total'), findsOneWidget);
    expect(_footerTotal(tester), '\$1,120.16');

    // Extra-legroom seat (+22) is added to the total with tax.
    await _tapSeat(tester, '12A');
    await tester.tap(find.descendant(
        of: find.byType(FlightCabinSelector), matching: find.text('2')));
    await tester.pumpAndSettle();
    await _tapSeat(tester, '14A');
    // (993 + 22) × 1.12 + 8 = 1,144.80
    expect(_footerTotal(tester), '\$1,144.80');

    // Profile currency change updates the price immediately.
    await setProfileCurrency('LYD');
    await tester.pumpAndSettle();
    expect(_footerTotal(tester), contains('7,326.720'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('continue with missing data scrolls to the first field error',
      (tester) async {
    usePhoneViewport(tester, height: 844);
    await tester.pumpWidget(detailsPage(
      _partnerFlight(),
      seats: () async => ApiResult.success(_map()),
    ));
    await tester.pumpAndSettle();

    await _tapContinue(tester);
    expect(find.text('This field is required').hitTestable(), findsWidgets);
    expect(find.text('Review & Pay'), findsNothing);

    // Details complete but no seat: the seat section shows its error.
    await fillTraveler(tester, 0, contact: true);
    await _tapContinue(tester);
    expect(
        find.byKey(const ValueKey('seat-error')).hitTestable(), findsOneWidget);
    expect(find.text('Choose a seat for every traveler'), findsOneWidget);
    expect(find.text('Review & Pay'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('seat numbers follow travelers and taken seats are disabled',
      (tester) async {
    final semantics = tester.ensureSemantics();
    usePhoneViewport(tester);
    await tester.pumpWidget(detailsPage(
      _partnerFlight(),
      passengers: 2,
      seats: () async => ApiResult.success(_map()),
    ));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Seat 12B, taken'), findsOneWidget);
    await _tapSeat(tester, '13A'); // traveler 1
    await _tapSeat(tester, '12A'); // traveler 2
    expect(
      find.descendant(
          of: find.byKey(const ValueKey('seat-13A')), matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: find.byKey(const ValueKey('seat-12A')), matching: find.text('2')),
      findsOneWidget,
    );
    final material = tester.widget<Material>(find.descendant(
        of: find.byKey(const ValueKey('seat-12A')),
        matching: find.byType(Material)));
    expect(material.color, AppColors.primary);
    semantics.dispose();
  });

  testWidgets('seat map failure shows "Seat selection not available" + retry',
      (tester) async {
    usePhoneViewport(tester);
    var calls = 0;
    await tester.pumpWidget(detailsPage(
      _partnerFlight(),
      seats: () async {
        calls++;
        return calls == 1
            ? ApiResult.failure('Seat map temporarily unavailable')
            : ApiResult.success(_map());
      },
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('Seat selection not available'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.textContaining('Seat selection not available'), findsNothing);
    expect(find.byType(FlightSeatMapView), findsOneWidget);
  });

  testWidgets('complete details open Pay with travelers, seats and total',
      (tester) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(detailsPage(
      _partnerFlight(),
      passengers: 2,
      seats: () async => ApiResult.success(_map()),
    ));
    await tester.pumpAndSettle();

    await fillTraveler(tester, 0, name: 'Omar Benali', contact: true);
    await fillTraveler(tester, 1, name: 'Salma Benali');
    await _tapSeat(tester, '13A');
    await _tapSeat(tester, '13B');
    await _tapContinue(tester);

    expect(find.text('Review & Pay'), findsOneWidget);
    expect(find.text('Omar Benali'), findsOneWidget);
    expect(find.text('Salma Benali'), findsOneWidget);
    expect(find.text('13A, 13B'), findsOneWidget);
    // 2 × 138 × 1.12 + 8 = 317.12; price lines use distinct labels.
    expect(find.text('Pay \$317.12'), findsOneWidget);
    expect(find.text('Ticket Price × 2'), findsOneWidget);
    expect(find.text('Taxes & Fees'), findsOneWidget);
    expect(find.text('Service Fee'), findsOneWidget);
    expect(
      tester.widget<AppButton>(find.byType(AppButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppButton>(find.byType(AppButton)).onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('works on a 360 px phone without overflow', (tester) async {
    usePhoneViewport(tester, width: 360, height: 3200);
    await tester.pumpWidget(detailsPage(
      _partnerFlight(),
      passengers: 3,
      seats: () async => ApiResult.success(_map()),
    ));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'Full name as shown on passport'),
        findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the nationality gives the code of the country', (tester) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(detailsPage(
      _partnerFlight(),
      seats: () async => ApiResult.success(_map()),
    ));
    await tester.pumpAndSettle();
    final code = find.widgetWithText(
        TextFormField, 'Issuing country code (for example, LY)');
    String shown() => tester.widget<TextFormField>(code).controller!.text;

    await chooseNationality(tester, find.byType(NationalityField));
    expect(shown(), 'LY');
    // It can still be another one.
    await tester.enterText(code, 'TN');
    await tester.pumpAndSettle();
    expect(shown(), 'TN');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the passport can be filled in again', (tester) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(detailsPage(
      flight('81'),
      bookings: FakeFlightBookingRepository()
        ..onPassport = ApiResult.success(PassportProfile.fromJson(
            const {'full_name': 'Salem Ali', 'passport_number': 'YA1234567'})),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'YA1234567'), 'ZZ7654321');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.password_outlined));
    await tester.pumpAndSettle();
    await _waitForMessage(tester);
    expect(find.widgetWithText(TextFormField, 'YA1234567'), findsOneWidget);
    expect(find.byIcon(Icons.password_outlined), findsNothing);
  });

  group('the pay page', () {
    late FakeFlightBookingRepository bookings;

    /// Opens the pay page for the traveler of the saved passport in seat 2A.
    Future<void> open(WidgetTester tester) async {
      usePhoneViewport(tester);
      bookings = FakeFlightBookingRepository()
        ..onPassport = ApiResult.success(PassportProfile.fromJson(const {
          'full_name': 'Salem Ali',
          'date_of_birth': '1990-04-12',
          'gender': 'M',
          'nationality': 'Libyan',
          'passport_number': 'YA1234567',
          'passport_issuing_country': 'LY',
          'passport_expiry': '2031-01-01',
        }));
      await tester.pumpWidget(detailsPage(flight('81'), bookings: bookings));
      await tester.pumpAndSettle();
      // It is filled in by itself.
      expect(find.byIcon(Icons.password_outlined), findsNothing);
      expect(find.text('Salem Ali'), findsOneWidget);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'YA1234567'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '1990-04-12'), findsOneWidget);
      expect(find.text('Male'), findsOneWidget);
      await _tapSeat(tester, '2A');
      await _tapContinue(tester);
      expect(find.text('Review & Pay'), findsOneWidget);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
    }

    Future<void> pay(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(AppButton, 'Pay \$162.56'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('says when the customer flies elsewhere', (tester) async {
      await open(tester);
      bookings.free = ApiResult.success(false);
      await pay(tester);

      final l10n =
          AppLocalizations.of(tester.element(find.byType(Scaffold).last));
      expect(find.text(l10n.flightConflictsBooking), findsOneWidget);
      expect(bookings.calls, isNot(contains('hold 81 [2A]')));
      await _waitForMessage(tester);
      expect(find.widgetWithText(AppButton, 'Pay \$162.56'), findsOneWidget);
    });

    testWidgets('says what the server says about the seats', (tester) async {
      await open(tester);
      bookings.held = ApiResult.failure('Seat 2A was sold');
      await pay(tester);
      expect(find.text('Seat 2A was sold'), findsOneWidget);
      await _waitForMessage(tester);
    });

    testWidgets('a seat can get lost while it is open', (tester) async {
      await open(tester);
      bookings.onSeats =
          () async => ApiResult.success(cabins(occupied: const {'2A'}));
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final l10n =
          AppLocalizations.of(tester.element(find.byType(Scaffold).last));
      expect(find.text(l10n.seatNoLongerAvailable), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _waitForMessage(tester);
      await pay(tester);
      expect(find.text('Choose a seat for every traveler'), findsWidgets);
      await _waitForMessage(tester);
    });
  });

  testWidgets('a traveler who is added later shows no mistakes yet',
      (tester) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(detailsPage(_partnerFlight()));
    await tester.pumpAndSettle();
    await _tapContinue(tester);
    final mistakes = find.text('This field is required').evaluate().length;
    expect(mistakes, greaterThan(5));

    await tester.tap(find.bySemanticsLabel('Adults +'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required'), findsNWidgets(mistakes));
  });

  testWidgets('without a flight there is only a way back', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: FlightMissing(),
    ));
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
  });
}
