import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/live/trip_live_activity.dart';
import 'package:scoutly/models/trip_model.dart';

TripModel _trip(int id, DateTime departs,
        {DateTime? arrives, String status = 'upcoming'}) =>
    TripModel(
      id: id,
      originCode: 'MJI',
      originCity: 'Tripoli',
      destinationCode: 'BEN',
      destinationCity: 'Benghazi',
      departureDate: departs,
      arrivalDate: arrives,
      flightNumber: 'LN$id',
      isDirect: true,
      status: status,
      selectedSeats: const ['12A', '12B'],
      bookingRef: 'SCT$id',
    );

void main() {
  final now = DateTime(2026, 12, 10, 9);

  test('picks the soonest flight departing within six hours', () {
    final picked = TripLiveActivity.pickTrip([
      _trip(1, now.add(const Duration(hours: 7))), // too far
      _trip(2, now.add(const Duration(hours: 5))),
      _trip(3, now.add(const Duration(hours: 2))),
    ], now);
    expect(picked?.id, 3);
  });

  test('keeps a flight in the air until it lands, then drops it', () {
    final departed = _trip(4, now.subtract(const Duration(minutes: 30)),
        arrives: now.add(const Duration(minutes: 40)));
    expect(TripLiveActivity.pickTrip([departed], now)?.id, 4);

    final landed = _trip(5, now.subtract(const Duration(hours: 2)),
        arrives: now.subtract(const Duration(minutes: 10)));
    expect(TripLiveActivity.pickTrip([landed], now), isNull);
  });

  test('without an arrival time assumes a 3 hour flight', () {
    final t = _trip(6, now.subtract(const Duration(hours: 2)));
    expect(TripLiveActivity.pickTrip([t], now)?.id, 6);
    final old = _trip(7, now.subtract(const Duration(hours: 4)));
    expect(TripLiveActivity.pickTrip([old], now), isNull);
  });

  test('ignores cancelled flights', () {
    final t =
        _trip(8, now.add(const Duration(hours: 1)), status: 'cancelled');
    expect(TripLiveActivity.pickTrip([t], now), isNull);
  });

  test('payload carries what the widget shows', () {
    final departs = DateTime.utc(2026, 12, 10, 12);
    final p = TripLiveActivity.payload(_trip(9, departs));
    expect(p['flightNumber'], 'LN9');
    expect(p['originCode'], 'MJI');
    expect(p['destinationCode'], 'BEN');
    expect(p['seats'], '12A, 12B');
    expect(p['departureAt'], departs.millisecondsSinceEpoch ~/ 1000);
    expect(p['boardingAt'], (p['departureAt'] as int) - 40 * 60);
    expect(p['arrivalAt'], (p['departureAt'] as int) + 3 * 3600);
    expect(TripLiveActivity.activityId(_trip(9, departs)), 'scoutly-trip-9');
  });
}
