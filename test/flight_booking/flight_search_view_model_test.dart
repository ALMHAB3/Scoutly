import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_search_view_model.dart';
import 'package:scoutly/models/flexible_flight_selection.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/flight_search.dart';

import 'fakes.dart';

void main() {
  late FakeFlightsRepository flights;
  setUp(() => flights = FakeFlightsRepository());

  FlightSearchViewModel open(
          [FlightSearchRouteArgs start = const FlightSearchRouteArgs()]) =>
      FlightSearchViewModel(
        start: start,
        flights: flights,
        clock: () => DateTime(2027, 5, 1, 9),
      );

  FlightSearchParams? ask(FlightSearchViewModel form) =>
      form.search(cityOf: (code) => 'city of $code');

  test('starts one way from Misrata to Tripoli in a week', () {
    final params = ask(open())!;
    expect(params.originCode, 'MRA');
    expect(params.originCity, 'city of MRA');
    expect(params.destinationCode, 'MJI');
    expect(params.departureDate, DateTime(2027, 5, 8, 9));
    expect(params.returnDate, isNull);
    expect(params.isRoundTrip, isFalse);
    expect(params.passengers, 1);
    expect(params.seatClass, 'economy');
    expect(params.isFlexible, isFalse);
    expect(flights.calls, ['remember MJI city of MJI']);
  });

  test('repeats a search that is changed', () {
    final params = ask(open(FlightSearchRouteArgs.of(FlightSearchParams(
      originCode: 'BEN',
      originCity: 'بنغازي',
      destinationCode: 'SEB',
      destinationCity: 'سبها',
      departureDate: DateTime(2027, 6, 1),
      returnDate: DateTime(2027, 6, 9),
      isRoundTrip: true,
      passengers: 3,
      seatClass: 'business',
    ))))!;
    expect((params.originCode, params.originCity), ('BEN', 'بنغازي'));
    expect((params.destinationCode, params.destinationCity), ('SEB', 'سبها'));
    expect(params.departureDate, DateTime(2027, 6, 1));
    expect(params.returnDate, DateTime(2027, 6, 9));
    expect(params.isRoundTrip, isTrue);
    expect(params.passengers, 3);
    expect(params.seatClass, 'business');
  });

  test('finds the airport of a city that comes without its code', () {
    final form = open(const FlightSearchRouteArgs(destinationCity: 'Benghazi'));
    expect(form.destination, (code: 'BEN', city: 'Benghazi'));
    // No airport there: the usual one, under its own name.
    final other = open(const FlightSearchRouteArgs(destinationCity: 'Nowhere'));
    expect(other.destination, (code: 'MJI', city: null));
  });

  test('starts from the airport next to the phone', () async {
    final answer = Completer<AirportOption?>();
    flights.onNearest = () => answer.future;
    final form = open();
    final done = form.startFromHere();
    expect(form.isLocating, isTrue);
    answer.complete(airport('BEN', 'Benghazi'));
    await done;
    expect(form.isLocating, isFalse);
    expect(form.origin.code, 'BEN');
  });

  test('does not replace the airport that was given or chosen', () async {
    flights.onNearest = () async => airport('BEN', 'Benghazi');
    final given = open(const FlightSearchRouteArgs(originCode: 'SEB'));
    await given.startFromHere();
    expect(given.origin.code, 'SEB');

    final answer = Completer<AirportOption?>();
    flights.onNearest = () => answer.future;
    final chosen = open();
    final done = chosen.startFromHere();
    chosen.chooseOrigin(airport('TOB', 'Tobruk'));
    answer.complete(airport('BEN', 'Benghazi'));
    await done;
    expect(chosen.origin.code, 'TOB');

    final swapped = open()..swap();
    flights.onNearest = () async => airport('BEN', 'Benghazi');
    await swapped.startFromHere();
    expect(swapped.origin.code, 'MJI');
    expect(swapped.destination.code, 'MRA');
  });

  test('searches nothing between an airport and itself', () {
    final form = open()..chooseDestination(airport('MRA', 'Misrata'));
    expect(ask(form), isNull);
    expect(flights.calls, isEmpty);
  });

  test('a round trip comes back a week later until a day is chosen', () {
    final form = open()..setRoundTrip(true);
    expect(form.returnDate, DateTime(2027, 5, 15, 9));
    form
      ..setReturn(DateTime(2027, 5, 20))
      ..setRoundTrip(false);
    expect(ask(form)!.returnDate, isNull);
    form.setRoundTrip(true);
    expect(ask(form)!.returnDate, DateTime(2027, 5, 20));
  });

  test('does not come back before leaving', () {
    final form = open()
      ..setRoundTrip(true)
      ..setDeparture(DateTime(2027, 6, 1));
    expect(form.returnDate, DateTime(2027, 6, 8));
    form
      ..setReturn(DateTime(2027, 6, 20))
      ..setDeparture(DateTime(2027, 6, 5));
    expect(form.returnDate, DateTime(2027, 6, 20));
  });

  test('flexible months replace the days', () {
    final form = open()
      ..setRoundTrip(true)
      ..setFlexible(FlexibleFlightSelection(
        departureMonths: [DateTime(2027, 7), DateTime(2027, 6)],
        tripDurationDays: 2,
        weekendsOnly: true,
      ));
    expect(form.departure, DateTime(2027, 6));
    expect(form.returnDate, DateTime(2027, 6, 3));
    final params = ask(form)!;
    expect(params.flexibleDepartureMonths, hasLength(2));
    expect(params.flexibleTripDurationDays, 2);
    expect(params.flexibleWeekendsOnly, isTrue);

    form.setDeparture(DateTime(2027, 6, 2));
    expect(form.flexible, isNull);
    expect(ask(form)!.isFlexible, isFalse);
  });

  test('flexible dates of this month start today', () {
    final form = open()
      ..setFlexible(FlexibleFlightSelection(
          departureMonths: [DateTime(2027, 5)], tripDurationDays: 30));
    expect(form.departure, DateTime(2027, 5, 1));
    // One way there is no return, until it is asked for.
    expect(form.returnDate, isNull);
    form.setRoundTrip(true);
    expect(form.returnDate, DateTime(2027, 5, 31));
  });
}
