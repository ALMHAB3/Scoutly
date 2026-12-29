import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_confirmation_view_model.dart';
import 'package:scoutly/models/flight_booking_model.dart';
import 'package:scoutly/models/flight_checkout_passenger.dart';

import 'fakes.dart';

void main() {
  late FakeFlightBookingRepository bookings;
  setUp(() => bookings = FakeFlightBookingRepository());

  final draft = FlightBookingDraft(
    flight: flight('81'),
    passengerCount: 1,
    seatClass: 'economy',
    seats: const ['1A'],
    returnDate: null,
    totalPrice: 780.5,
    currencyCode: 'LYD',
    extras: const ['extra_baggage'],
    paymentAttemptId: 7,
    travelers: const [FlightCheckoutPassenger(name: 'Salem Ali', seat: '1A')],
  );

  FlightBookingConfirmation confirmed([Map<String, Object?> more = const {}]) =>
      FlightBookingConfirmation.fromJson({
        'booking': {
          'reference': 'ZT-REF-9',
          'total_price': 162.56,
          ...more,
        },
        'trip': {
          'id': 5,
          'airline': 'Scoutly Air',
          'departure_date': '2027-09-05T06:14:00',
          'arrival_date': '2027-09-05T07:03:00',
        },
      });

  FlightConfirmationViewModel create([FlightBookingDraft? other]) =>
      FlightConfirmationViewModel(other ?? draft, bookings: bookings);
  Future<void> confirm(FlightConfirmationViewModel booking) =>
      booking.confirm(title: 'Booked', subtitle: 'Misrata to Tripoli');

  test('books the flight and tells about it', () async {
    final answer = Completer<ApiResult<FlightBookingConfirmation>>();
    bookings.onConfirm = (sent) {
      expect(sent, same(draft));
      return answer.future;
    };
    final booking = create();
    final done = confirm(booking);
    expect(booking.isLoading, isTrue);
    answer.complete(ApiResult.success(confirmed()));
    await done;
    expect(booking.isLoading, isFalse);
    expect(booking.reference, 'ZT-REF-9');
    // What the server leaves out is as it was paid.
    expect(booking.seats, ['1A']);
    expect(booking.extras, ['extra_baggage']);
    expect(bookings.calls,
        ['confirm', 'announce Booked: Misrata to Tripoli ZT-REF-9']);
  });

  test('shows the seats and extras that the server booked', () async {
    bookings.onConfirm = (_) async => ApiResult.success(confirmed({
          'seats': ['2C'],
          'extras': ['flexible_ticket'],
        }));
    final booking = create();
    await confirm(booking);
    expect(booking.seats, ['2C']);
    expect(booking.extras, ['flexible_ticket']);
  });

  test('a paid flight can be confirmed again after a failure', () async {
    bookings.onConfirm = (_) async => ApiResult.failure('offline');
    final booking = create();
    await confirm(booking);
    expect(booking.hasFailed, isTrue);
    expect(booking.error, 'offline');
    expect(bookings.calls, ['confirm']);

    bookings.onConfirm = (_) async => throw StateError('no answer');
    await confirm(booking);
    expect(booking.hasFailed, isTrue);
    expect(booking.error, isNull);

    bookings.onConfirm = (_) async => ApiResult.success(confirmed());
    await confirm(booking);
    expect(booking.hasFailed, isFalse);
    expect(booking.reference, 'ZT-REF-9');
  });

  test('is not sent twice at the same time', () async {
    final answer = Completer<ApiResult<FlightBookingConfirmation>>();
    bookings.onConfirm = (_) => answer.future;
    final booking = create();
    final first = confirm(booking);
    await confirm(booking);
    answer.complete(ApiResult.success(confirmed()));
    await first;
    await confirm(booking);
    expect(bookings.calls.where((call) => call == 'confirm'), hasLength(1));
  });

  test('a ticket without a name is for the customer', () {
    expect(create().customerName, 'Salem');
    bookings.user = null;
    expect(create().customerName, isNull);
  });

  test('makes one file of the tickets at a time', () async {
    final booking = create();
    final making = Completer<void>();
    var made = 0;
    Future<void> make() {
      made++;
      return making.future;
    }

    final first = booking.saveTickets(make);
    expect(booking.isSaving, isTrue);
    expect(await booking.saveTickets(make), isTrue);
    making.complete();
    expect(await first, isTrue);
    expect(made, 1);
    expect(booking.isSaving, isFalse);
    expect(
        await booking.saveTickets(() async => throw StateError('x')), isFalse);
    expect(booking.isSaving, isFalse);
  });

  test('tells about the booking also when the page was closed', () async {
    final answer = Completer<ApiResult<FlightBookingConfirmation>>();
    bookings.onConfirm = (_) => answer.future;
    final booking = create();
    final done = confirm(booking);
    booking.dispose();
    answer.complete(ApiResult.success(confirmed()));
    await done;
    expect(bookings.calls.last, startsWith('announce'));
  });
}
