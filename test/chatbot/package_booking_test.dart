import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/models/flight_checkout_passenger.dart';
import 'package:scoutly/models/package_booking.dart';
import 'package:scoutly/models/travel_package_proposal.dart';

import 'fakes.dart';

void main() {
  test('broken packages are ignored', () {
    expect(TravelPackageProposal.tryParse({'items': []}), isNull);
    expect(TravelPackageProposal.tryParse(packageJson([])), isNull);
    expect(TravelPackageProposal.tryParse('nope'), isNull);
  });

  test('a flight of a package is a flight like any other', () {
    final flight = package([packageItem('flight', price: 321.12)])
        .flights
        .single
        .toFlight();
    expect(flight.id, 'partner-7');
    expect((flight.airline, flight.flightNumber), ('Scoutly Air', 'ZT 7'));
    expect((flight.originCode, flight.destinationCity), ('MJI', 'Benghazi'));
    expect(flight.departureTime, DateTime(2026, 12, 11, 8));
    expect(flight.durationMinutes, 65);
    expect(flight.economyPrice, 321.12);
  });

  test('every booked flight keeps its own travelers', () {
    final proposal = package([
      packageItem('flight', price: 300),
      packageItem('flight', price: 100, id: 8),
      packageItem('hotel', price: 50),
    ]);
    final draft = PackageBookingDraft(
      proposal: proposal,
      flights: [
        for (final (i, item) in proposal.flights.indexed)
          (
            item: item,
            seats: ['${i + 1}A'],
            travelers: [
              FlightCheckoutPassenger(name: 'T$i', seat: '${i + 1}A')
            ],
          ),
      ],
      charge: (amount: 450, currency: 'USD'),
      language: 'en',
    );
    final receipt = PackageReceipt.of(draft, {
      'reference': 'PK-1',
      'bookings': [
        {'type': 'flight', 'reference': 'A', 'price': 300},
        {'type': 'hotel', 'reference': 'B', 'summary': 'x', 'price': '50'},
        {'type': 'flight', 'reference': 'C', 'price': null},
        {'type': 'visa', 'status': 'requested'},
        'broken',
      ],
    });
    expect(receipt.reference, 'PK-1');
    expect(receipt.paid.amount, 450);
    expect([for (final b in receipt.bookings) b.type],
        ['flight', 'hotel', 'flight', 'visa']);
    expect([for (final b in receipt.bookings) b.price], [300, 50, null, null]);
    expect(receipt.bookings.last.isRequested, isTrue);
    expect(receipt.bookings[1].flight, isNull);
    expect(receipt.bookings[0].flight!.travelers.single.name, 'T0');
    expect(receipt.bookings[2].flight!.travelers.single.name, 'T1');
    expect(draft.toJson().containsKey('payment_attempt_id'), isFalse);
  });

  test('an answer without bookings is still a receipt', () {
    final receipt = PackageReceipt.of(
      PackageBookingDraft(
        proposal: package([packageItem('hotel')]),
        flights: const [],
        charge: (amount: 1, currency: 'USD'),
        language: 'en',
      ),
      const {},
    );
    expect(receipt.reference, '');
    expect(receipt.bookings, isEmpty);
  });
}
