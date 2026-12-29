import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/logic/flexible_flight_selection.dart';
import 'package:scoutly/features/flight_booking/logic/flight_controller.dart';
import 'package:scoutly/features/home/view_models/flight_card_view_model.dart';

import 'fakes.dart';

void main() {
  final now = DateTime(2026, 5, 10, 14, 30);
  late FakeHomeRepository home;
  late FlightCardViewModel card;
  setUp(() {
    home = FakeHomeRepository();
    card = FlightCardViewModel(home: home, clock: () => now);
  });

  String route() => '${card.origin.code}-${card.destination.code}';

  Future<FlightSearchParams?> searched() async {
    FlightSearchParams? sent;
    await card.search((params) async => sent = params);
    return sent;
  }

  test('it starts with a week from Misrata to Tripoli, in a week', () async {
    expect(route(), 'MRA-MJI');
    final params = (await searched())!;
    expect([params.originCode, params.originCity], ['MRA', 'Misrata']);
    expect(
        [params.destinationCode, params.destinationCity], ['MJI', 'Tripoli']);
    expect(params.departureDate, now.add(const Duration(days: 7)));
    expect(params.returnDate, now.add(const Duration(days: 14)));
    expect(params.isRoundTrip, isTrue);
    expect([params.passengers, params.seatClass], [1, 'economy']);
    expect(params.isFlexible, isFalse);
  });

  group('the airports to choose from', () {
    test("are the server's", () async {
      home.search = (_) async => found([airport('MRA', 'Misurata')]);
      await card.loadAirports();
      expect(home.calls, ['airports ""']);
      expect(card.airports.single.city, 'Misurata');
      expect((await searched())!.originCity, 'Misurata');
    });

    test('are the known ones without an answer', () async {
      final known = card.airports;
      expect(known, isNotEmpty);
      await card.loadAirports();
      expect(card.airports, known);
      home.search = (_) async => throw Exception('offline');
      await card.loadAirports();
      expect(card.airports, known);
    });
  });

  group('the nearest airport', () {
    test('becomes the origin', () async {
      home.nearest = airport('SEB', 'Sebha');
      await card.startFromHere();
      expect(route(), 'SEB-MJI');
    });

    test('moves the proposed destination away when it is the same', () async {
      home.nearest = airport('MJI', 'Tripoli');
      await card.startFromHere();
      expect(route(), 'MJI-BEN');
    });

    test('never changes what the customer chose', () async {
      home.nearest = airport('MJI', 'Tripoli');
      card.destination = airport('MJI', 'Tripoli');
      await card.startFromHere();
      expect(route(), 'MRA-MJI');

      card.origin = airport('SEB', 'Sebha');
      home.nearest = airport('BEN', 'Benghazi');
      await card.startFromHere();
      expect(route(), 'SEB-MJI');
    });

    test('comes too late after a swap', () async {
      home.nearest = airport('SEB', 'Sebha');
      card.swap();
      await card.startFromHere();
      expect(route(), 'MJI-MRA');
    });

    test('is unknown without the location', () async {
      await card.startFromHere();
      expect(route(), 'MRA-MJI');
    });
  });

  test('a chosen airport joins the list', () {
    final before = card.airports.length;
    card.destination = airport('XYZ', 'New Town');
    expect(card.airports, hasLength(before + 1));
    card.destination = airport('XYZ', 'Newer Town');
    expect(card.airports, hasLength(before + 1));
    expect(card.airports.last.city, 'Newer Town');
  });

  group('dates', () {
    final leaving = now.add(const Duration(days: 7));

    test('a later departure moves a return that came before it', () {
      card.departureDate = leaving.add(const Duration(days: 3));
      expect(card.returnDate, now.add(const Duration(days: 14)));
      card.departureDate = leaving.add(const Duration(days: 30));
      expect(card.returnDate, leaving.add(const Duration(days: 37)));
    });

    test('one way sends no return and keeps it for later', () async {
      card.isRoundTrip = false;
      expect((await searched())!.returnDate, isNull);
      card.isRoundTrip = true;
      expect((await searched())!.returnDate, now.add(const Duration(days: 14)));
    });

    test('flexible months start with the first of them', () async {
      card.flexible = FlexibleFlightSelection(
        departureMonths: [DateTime(2026, 8), DateTime(2026, 7)],
        tripDurationDays: 5,
      );
      final params = (await searched())!;
      expect(params.departureDate, DateTime(2026, 7));
      expect(params.returnDate, DateTime(2026, 7, 6));
      expect(params.flexibleDepartureMonths, hasLength(2));
      expect(params.flexibleTripDurationDays, 5);
      expect(params.flexibleWeekendsOnly, isFalse);
    });

    test('the current month starts today', () {
      card.flexible = FlexibleFlightSelection(
        departureMonths: [DateTime(2026, 5)],
        tripDurationDays: 2,
        weekendsOnly: true,
      );
      expect(card.departureDate, DateTime(2026, 5, 10));
    });

    test('a return after flexible one-way days follows their length', () {
      card.isRoundTrip = false;
      card.flexible = FlexibleFlightSelection(
        departureMonths: [DateTime(2026, 7)],
        tripDurationDays: 5,
      );
      expect(card.returnDate, now.add(const Duration(days: 14)));
      card.isRoundTrip = true;
      expect(card.returnDate, DateTime(2026, 7, 6));
    });

    test('a chosen day ends the flexible ones', () {
      card.flexible = FlexibleFlightSelection(
        departureMonths: [DateTime(2026, 7)],
        tripDurationDays: 5,
      );
      card.returnDate = DateTime(2026, 7, 20);
      expect(card.flexible, isNull);
      expect(card.returnDate, DateTime(2026, 7, 20));
    });
  });

  test('a search between the same airports is not opened', () async {
    card.destination = airport('MRA', 'Misrata');
    expect(await card.search((_) async => fail('opened')), isFalse);
  });

  test('it is busy while the results are open', () async {
    final results = Completer<void>();
    final search = card.search((_) => results.future);
    expect(card.isSearching, isTrue);
    results.complete();
    expect(await search, isTrue);
    expect(card.isSearching, isFalse);
  });
}
