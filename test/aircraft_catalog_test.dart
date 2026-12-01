import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/aircraft/aircraft_catalog.dart';
import 'package:scoutly/features/flight_booking/presentation/screens/flight_seat_map_view.dart';
import 'package:scoutly/models/flight_seat_map.dart';

void main() {
  test('catalog lists the Libyan fleet with valid seat maps', () {
    final ids = libyanFleetAircraft.map((a) => a.id).toSet();
    expect(ids.length, libyanFleetAircraft.length);
    expect(
        ids,
        containsAll([
          'atr72',
          'crj900',
          'airbus_a320',
          'airbus_a321',
          'boeing_737_800',
          'airbus_a330_200',
          'embraer_e190'
        ]));
    for (final aircraft in libyanFleetAircraft) {
      expect(aircraft.rowCount, inInclusiveRange(1, 40), reason: aircraft.id);
      expect(aircraft.letters, aircraftLayoutLetters[aircraft.seatLayout]);
    }
    expect(aircraftFor('airbus_a330_300').seatCapacity, 288);
    expect(aircraftFor(null, seatLayout: '2-2').id, 'atr72');
    expect(aircraftFor('unknown').id, 'airbus_a320');
  });

  test('seat map accepts a 36-row wide-body cabin', () {
    final map = FlightSeatMap.fromJson({
      'row_count': 36,
      'seat_letters': aircraftLayoutLetters['2-4-2'],
      'occupied_seats': ['1K'],
      'extra_legroom_rows': [1, 16],
      'fares': [
        {
          'id': 'economy',
          'label': 'Economy',
          'price': 200,
          'available_seats': 280,
          'shared_inventory': true
        },
      ],
      'cabins': [
        {
          'id': '1',
          'name': 'Cabin 1',
          'rows': List.generate(36, (i) => i + 1),
          'total_seats': 288,
          'available_seats': 280
        },
      ],
      'pricing': {
        'extra_legroom_fee': 15,
        'tax_rate': .12,
        'booking_fee': 12,
        'extras': <String, dynamic>{},
      },
    });
    expect(map.seatLetters.length, 8);
    expect(map.rowCount, 36);
  });

  testWidgets('wide-body seat map has two aisles and fits a phone',
      (tester) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: FlightSeatMapView(
            rows: const [1, 2],
            seatLetters: aircraftLayoutLetters['2-4-2']!,
            extraLegroomRows: const {},
            occupiedSeats: const {},
            selectedSeats: const {},
            enabled: true,
            onSeatTap: (_) {},
          ),
        ),
      ),
    ));
    final c = tester.getRect(find.byKey(const ValueKey('seat-1C')));
    final d = tester.getRect(find.byKey(const ValueKey('seat-1D')));
    final g = tester.getRect(find.byKey(const ValueKey('seat-1G')));
    final h = tester.getRect(find.byKey(const ValueKey('seat-1H')));
    final k = tester.getRect(find.byKey(const ValueKey('seat-1K')));
    expect(d.left - c.right, greaterThan(15)); // first aisle
    expect(h.left - g.right, greaterThan(15)); // second aisle
    expect(k.right, lessThanOrEqualTo(360));
    expect(find.text('1'), findsNWidgets(2)); // row number in each aisle
    expect(tester.takeException(), isNull);
  });
}
