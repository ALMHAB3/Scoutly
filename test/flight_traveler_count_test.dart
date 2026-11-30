import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/models/flight_seat_map.dart';
import 'package:scoutly/models/flight_model.dart';

import 'support/trip_details_harness.dart';

FlightModel _flight() => FlightModel(
      id: '1',
      airline: 'Test airline',
      airlineCode: 'TEST',
      flightNumber: 'TEST 656',
      originCode: 'MRA',
      originCity: 'Misrata',
      destinationCode: 'MJI',
      destinationCity: 'Tripoli',
      departureTime: DateTime(2035, 9, 5, 6, 14),
      arrivalTime: DateTime(2035, 9, 5, 7, 14),
      durationMinutes: 60,
      isDirect: true,
      stops: 0,
      economyPrice: 138,
      seatsAvailable: 20,
    );

Future<void> _tapCounter(WidgetTester tester, String semantics) async {
  final button = find.bySemanticsLabel(semantics);
  await tester.ensureVisible(button.first);
  await tester.tap(button.first);
  await tester.pumpAndSettle();
}

const _seatMap = FlightSeatMap(
  rowCount: 6,
  seatLetters: ['A', 'B', 'C', 'D'],
  extraLegroomRows: {1, 4},
  occupiedSeats: {'3A'},
  fares: [
    FlightSeatFare(
        id: 'economy',
        label: 'Economy',
        price: 138,
        availableSeats: 20,
        sharedInventory: true),
  ],
  cabins: [
    FlightSeatCabin(
        id: '1',
        name: 'Cabin 1',
        rows: [1, 2, 3, 4, 5, 6],
        totalSeats: 24,
        availableSeats: 20),
  ],
  extraLegroomFee: 15,
  taxRate: .12,
  bookingFee: 12,
  extras: {},
);

void main() {
  for (final label in ['Adults', 'Children', 'Infants']) {
    testWidgets('removing a filled-in $label traveler with a seat map',
        (tester) async {
      usePhoneViewport(tester);
      await setProfileCurrency('USD');
      await tester.pumpWidget(tripApp(
        controller: tripController(_flight()),
        loader: (_) async => ApiResult.success(_seatMap),
      ));
      await tester.pumpAndSettle();

      await _tapCounter(tester, '$label +');
      final fields = find.byType(TextFormField);
      await tester.ensureVisible(fields.last);
      await tester.tap(fields.last);
      await tester.enterText(fields.last, 'Test');
      await tester.pump();
      if (label != 'Infants') {
        await tester.ensureVisible(find.byKey(const ValueKey('seat-2A')));
        await tester.tap(find.byKey(const ValueKey('seat-2A')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const ValueKey('seat-2B')));
        await tester.tap(find.byKey(const ValueKey('seat-2B')));
        await tester.pumpAndSettle();
      }
      await _tapCounter(tester, '$label −');

      expect(tester.takeException(), isNull);
      expect(find.byKey(ValueKey('count-$label')), findsOneWidget);
    });
  }

  for (final label in ['Adults', 'Children', 'Infants']) {
    testWidgets('adding then removing $label keeps the screen working',
        (tester) async {
      usePhoneViewport(tester);
      await setProfileCurrency('USD');
      await tester.pumpWidget(tripApp(controller: tripController(_flight())));
      await tester.pumpAndSettle();

      await _tapCounter(tester, '$label +');
      if (label != 'Adults') {
        expect(tester.widget<Text>(find.byKey(ValueKey('count-$label'))).data,
            '1');
      }
      await _tapCounter(tester, '$label −');

      expect(tester.takeException(), isNull);
      expect(find.byKey(ValueKey('count-$label')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(ValueKey('count-$label'))).data,
        label == 'Adults' ? '1' : '0',
      );
    });
  }
}
