import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/presentation/screens/flight_seat_map_view.dart';

void main() {
  testWidgets('shows every aircraft row and blocks booked seats',
      (tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tapped = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: FlightSeatMapView(
            rows: List.generate(30, (i) => i + 1),
            seatLetters: const ['A', 'B', 'C', 'D', 'E', 'F'],
            extraLegroomRows: const {1},
            occupiedSeats: const {'3D'},
            selectedSeats: const {},
            enabled: true,
            onSeatTap: tapped.add,
          ),
        ),
      ),
    ));

    // The whole cabin is laid out (no hidden horizontal rows): 30 × 6 seats.
    for (final seat in ['1A', '15C', '30F']) {
      expect(find.byKey(ValueKey('seat-$seat')), findsOneWidget);
    }
    expect(find.byType(InkWell), findsNWidgets(180));
    final last = tester.getRect(find.byKey(const ValueKey('seat-30F')));
    expect(last.right, lessThanOrEqualTo(390));

    // A booked seat is drawn with an ✕ and cannot be chosen.
    await tester.tap(find.byKey(const ValueKey('seat-3D')));
    await tester.tap(find.byKey(const ValueKey('seat-3E')));
    expect(tapped, ['3E']);
    expect(
      find.descendant(
          of: find.byKey(const ValueKey('seat-3D')),
          matching: find.byIcon(Icons.close_rounded)),
      findsOneWidget,
    );
  });
}
