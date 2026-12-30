import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_confirmation_view_model.dart';
import 'package:scoutly/features/flight_booking/views/flight_confirmation_screen.dart';
import 'package:scoutly/features/flight_booking/views/widgets/flight_ticket_card.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/flight_booking_model.dart';
import 'package:scoutly/models/flight_checkout_passenger.dart';

import '../downloads.dart';
import 'details_page.dart';
import 'fakes.dart';

void main() {
  late FakeFlightBookingRepository bookings;

  setUp(() => bookings = FakeFlightBookingRepository()
    ..onConfirm = (_) async => ApiResult.success(_confirmed()));

  Widget page(List<FlightCheckoutPassenger> travelers) => MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: FlightConfirmationScreen(
          draft: FlightBookingDraft(
            flight: flight('81'),
            passengerCount: 1,
            seatClass: 'economy',
            seats: const ['2A'],
            returnDate: null,
            totalPrice: 757.76,
            currencyCode: 'LYD',
            extras: const ['extra_baggage'],
            travelers: travelers,
          ),
          create: (draft) =>
              FlightConfirmationViewModel(draft, bookings: bookings),
        ),
      );

  testWidgets('one traveler gets one ticket with the paid price',
      (tester) async {
    usePhoneViewport(tester, height: 1600);
    await tester.pumpWidget(
        page(const [FlightCheckoutPassenger(name: 'Omar Benali', seat: '2A')]));
    await tester.pumpAndSettle();

    expect(find.byType(FlightTicketCard), findsOneWidget);
    expect(find.text('Omar Benali'), findsOneWidget);
    expect(find.text('ZT-1'), findsOneWidget);
    // Not the total of the server, which is in dollars.
    expect(find.textContaining('757.760'), findsOneWidget);
    expect(find.text('Extra baggage'), findsOneWidget);
    expect(bookings.calls.last, contains('Misrata'));

    final phone = FakePhone();
    await tester.tap(find.text('Save ticket (PDF)'));
    await tester.pumpAndSettle();
    expect(
        phone.downloads, [(name: 'scoutly-tickets-ZT-1.pdf', start: '%PDF-')]);
    expect(find.textContaining('Downloads folder'), findsOneWidget);
  });

  testWidgets('more travelers get a ticket each and one total', (tester) async {
    usePhoneViewport(tester, height: 2600);
    await tester.pumpWidget(page(const [
      FlightCheckoutPassenger(name: 'Omar Benali', seat: '2A'),
      FlightCheckoutPassenger(
          type: FlightTravelerType.infant, name: 'Salma Benali'),
    ]));
    await tester.pumpAndSettle();

    expect(find.byType(FlightTicketCard), findsNWidgets(2));
    expect(find.text('Ticket 2 of 2 · Infant'), findsOneWidget);
    expect(find.text('On lap'), findsOneWidget);
    expect(find.byKey(const ValueKey('booking-total')), findsOneWidget);
    expect(find.textContaining('757.760'), findsOneWidget);
    expect(find.text('Save all tickets (PDF)'), findsOneWidget);
  });

  testWidgets('a failed confirmation can be repeated', (tester) async {
    usePhoneViewport(tester, height: 1600);
    bookings.onConfirm = (_) async => ApiResult.failure('Seats are gone');
    await tester.pumpWidget(page(const []));
    await tester.pumpAndSettle();
    expect(find.text('Seats are gone'), findsOneWidget);

    bookings.onConfirm = (_) async => ApiResult.success(_confirmed());
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(FlightTicketCard), findsOneWidget);
    // The name of the account.
    expect(find.text('Salem'), findsOneWidget);
  });
}

FlightBookingConfirmation _confirmed() =>
    FlightBookingConfirmation.fromJson(const {
      'booking': {
        'reference': 'ZT-1',
        'total_price': 118.4,
        'seats': ['2A'],
      },
      'trip': <String, dynamic>{'id': 1},
    });
