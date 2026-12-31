import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/booking/booking_changes.dart';
import 'package:scoutly/features/trips/data/trips_repository.dart';
import 'package:scoutly/features/trips/view_models/my_trips_view_model.dart';
import 'package:scoutly/models/booking_model.dart';

import 'fakes.dart';

void main() {
  final now = DateTime(2027, 3, 10, 12);
  DateTime day(int offset) => now.add(Duration(days: offset));
  late FakeTripsRepository trips;
  setUp(() => trips = FakeTripsRepository());

  MyTripsViewModel open() {
    final viewModel = MyTripsViewModel(trips: trips, clock: () => now);
    addTearDown(viewModel.dispose);
    return viewModel;
  }

  group('one trip', () {
    test('attraction and package bookings appear in the tours category', () {
      for (final (type, kind) in [
        (BookingType.hotel, TripKind.hotel),
        (BookingType.car, TripKind.car),
        (BookingType.attraction, TripKind.tour),
        (BookingType.package, TripKind.tour),
        (BookingType.visa, TripKind.tour),
      ]) {
        expect(TripItem.ofBooking(booking(type: type), now).kind, kind);
      }
    });

    test('its dates say whether it is coming, running or over', () {
      for (final (status, start, end, tab) in [
        ('upcoming', 1, 2, TripTab.upcoming),
        ('upcoming', -1, 1, TripTab.active),
        ('upcoming', -2, -1, TripTab.completed),
        // A visit at noon whose end was stored as midnight of its day.
        ('upcoming', 1, -1, TripTab.upcoming),
        ('completed', 1, 2, TripTab.completed),
        (' Cancelled ', 1, 2, TripTab.cancelled),
      ]) {
        final item = TripItem.ofBooking(
            booking(status: status, date: day(start), end: day(end)), now);
        expect(item.status, tab, reason: '$status $start..$end');
        expect(item.canReview, tab == TripTab.completed);
        expect(item.isOpen, tab == TripTab.upcoming || tab == TripTab.active);
      }
    });

    test('a flight lasts until it lands, or until the day after the return',
        () {
      expect(TripItem.ofFlight(flight(leaves: now), now).end,
          now.add(const Duration(hours: 6)));
      expect(TripItem.ofFlight(flight(leaves: now, lands: day(1)), now).end,
          day(1));
      expect(TripItem.ofFlight(flight(leaves: now, back: day(5)), now).end,
          day(6));
    });

    test('a flight shows what was paid, else its price', () {
      final paid = TripItem.ofFlight(flight(price: 100, paid: 480), now);
      expect((paid.price, paid.priceCurrencyCode), (480, 'LYD'));
      final priced = TripItem.ofFlight(flight(price: 100), now);
      expect((priced.price, priced.priceCurrencyCode), (100, 'USD'));
    });

    test('a transfer without a time is not a trip yet', () {
      expect(TripItem.ofTransfer(transfer(withoutTime: true), now), isNull);
      final item = TripItem.ofTransfer(transfer(pickup: day(3)), now)!;
      expect((item.kind, item.title), (TripKind.transfer, 'Airport → Hotel'));
      expect(item.end, day(3).add(const Duration(minutes: 45)));
    });
  });

  test('flights, bookings and transfers are one list, soonest first', () async {
    trips
      ..storedFlights = [flight(leaves: day(12))]
      ..storedBookings = [
        booking(id: '1', date: day(14)),
        booking(id: '2', date: day(-9), end: day(-8)),
        booking(id: '3', date: day(-5), end: day(-4)),
      ]
      ..storedTransfers = [transfer(pickup: day(3))];
    final page = open();
    final reading = page.reload();
    expect(page.isLoading, isTrue);
    await reading;
    expect(page.isLoading, isFalse);
    expect([for (final item in page.visibleItems) item.kind],
        [TripKind.transfer, TripKind.flight, TripKind.hotel]);

    page.tab = TripTab.completed;
    expect([for (final item in page.visibleItems) item.booking?.id], ['3', '2'],
        reason: 'past trips start with the latest');
    expect(page.countFor(TripTab.upcoming), 3);
    page.filter = TripFilter.transfers;
    expect(page.visibleItems, isEmpty);
    expect(page.countFor(TripTab.upcoming), 1);
  });

  test('a source that fails leaves the others, and nothing old', () async {
    trips
      ..storedFlights = [flight(leaves: day(12))]
      ..storedBookings = [booking(date: day(14))];
    final page = open();
    await page.reload();
    expect(page.loadFailed, isFalse);
    trips.failing.add('bookings');
    await page.reload();
    expect(page.loadFailed, isTrue);
    expect(page.visibleItems.single.kind, TripKind.flight);
  });

  test('the lock screen follows the flights that were read', () async {
    trips.storedFlights = [flight()];
    final page = open();
    await page.reload();
    trips.failing.add('flights');
    await page.reload();
    expect(trips.onLockScreen, [trips.storedFlights]);
  });

  test('a change elsewhere in the app reads the trips again', () async {
    final page = open();
    trips.changed.value++;
    await pumpEventQueue();
    expect(trips.calls, ['flights', 'bookings', 'transfers']);
    expect(page.isLoading, isFalse);
  });

  test('only the last of several readings counts', () async {
    final page = open();
    trips.storedFlights = [flight(leaves: day(1))];
    final first = page.reload();
    trips.storedFlights = [];
    await page.reload();
    await first;
    expect(page.visibleItems, isEmpty);
  });

  test('a booking tells the page that something changed', () {
    var changes = 0;
    void count() => changes++;
    final listened = const TripsRepository().changes..addListener(count);
    BookingChanges.instance.report();
    listened.removeListener(count);
    BookingChanges.instance.report();
    expect(changes, 1);
  });

  group('a pull', () {
    test('reads the trips again without a loader', () async {
      trips.storedBookings = [booking(id: 'a', date: day(2))];
      final viewModel = open();
      await viewModel.reload();
      trips.calls.clear();
      trips.storedBookings = [booking(id: 'b', date: day(2))];
      final loaders = <bool>[];
      viewModel.addListener(() => loaders.add(viewModel.isLoading));
      expect(await viewModel.refresh(), isTrue);
      expect(trips.calls, ['flights', 'bookings', 'transfers']);
      expect(viewModel.visibleItems.single.booking?.id, 'b');
      expect(loaders, [false]);
    });

    test('keeps the kind of trips that has no answer', () async {
      trips
        ..storedBookings = [booking(date: day(2))]
        ..storedFlights = [flight(leaves: day(3))];
      final viewModel = open();
      await viewModel.reload();
      trips.failing.add('bookings');
      trips.storedFlights = [];
      expect(await viewModel.refresh(), isFalse);
      expect(viewModel.visibleItems.single.booking, isNotNull);
      expect(viewModel.loadFailed, isFalse,
          reason: 'the page already says that the pull failed');
    });
  });
}
