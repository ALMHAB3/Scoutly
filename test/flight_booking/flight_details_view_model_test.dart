import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_details_view_model.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_traveler.dart';
import 'package:scoutly/models/flight_checkout_passenger.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/flight_seat_map.dart';
import 'package:scoutly/models/passport_profile.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../booking/fakes.dart';
import 'fakes.dart';

const _adult = FlightTravelerType.adult;
const _child = FlightTravelerType.child;
const _infant = FlightTravelerType.infant;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeFlightBookingRepository bookings;
  late int lost;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CurrencyService.instance.selectCode('USD');
    bookings = FakeFlightBookingRepository();
    lost = 0;
  });

  FlightDetailsViewModel create({
    int passengers = 1,
    String seatClass = 'economy',
    DateTime? returnDate,
    FlightModel? chosen,
  }) {
    final details = FlightDetailsViewModel((
      flight: chosen ?? flight('81'),
      search: search(
          passengers: passengers, seatClass: seatClass, returnDate: returnDate),
    ), bookings: bookings);
    addTearDown(details.dispose);
    return details;
  }

  Future<FlightDetailsViewModel> open(
      {int passengers = 1, String seatClass = 'economy'}) async {
    final details = create(passengers: passengers, seatClass: seatClass);
    await details.start(onSeatLost: () => lost++);
    return details;
  }

  void fill(FlightDetailsViewModel details) {
    for (final traveler in details.travelers) {
      details.update(
          traveler,
          traveler.details.copyWith(
            name: 'Salem Ali',
            dateOfBirth: switch (traveler.type) {
              _adult => '1990-04-12',
              _child => '2020-04-12',
              _infant => '2027-04-12',
            },
            gender: 'M',
            nationality: 'Libyan',
            passportNumber: 'YA1234567',
            passportIssuingCountry: 'LY',
            passportExpiry: '2031-01-01',
          ));
    }
  }

  List<FlightTravelerType> types(FlightDetailsViewModel details) =>
      [for (final traveler in details.travelers) traveler.type];
  List<String?> seats(FlightDetailsViewModel details) =>
      [for (final traveler in details.seated) traveler.details.seat];

  group('travelers', () {
    test('the first one is the customer', () async {
      final details = await open(passengers: 2);
      expect(types(details), [_adult, _adult]);
      final first = details.travelers.first;
      expect(first.details.name, 'Salem');
      expect(first.details.email, 'a@example.com');
      expect(first.details.phone, '0911234567');
      expect(first.isOpen, isFalse);
      expect(details.travelers.last.details.name, '');
      expect(details.travelers.last.isOpen, isTrue);
    });

    test('nobody is known without an account', () async {
      bookings.user = null;
      bookings.onPassport = ApiResult.success(PassportProfile.fromJson(
          const {'full_name': 'Salem Ali', 'passport_number': 'YA1234567'}));
      final details = await open();
      expect(details.travelers.single.details.name, '');
      expect(details.travelers.single.isOpen, isTrue);
      expect(details.offersSavedPassport, isFalse);
    });

    test('are nine at most, adults first', () async {
      final details = await open(passengers: 12);
      expect(details.travelers, hasLength(9));
      expect(details.canAdd(_adult), isFalse);
      expect(details.canAdd(_child), isFalse);
      expect(details.canAdd(_infant), isTrue);

      final few = await open()
        ..add(_infant)
        ..add(_child)
        ..add(_adult);
      expect(types(few), [_adult, _adult, _child, _infant]);
      expect(few.count(_adult), 2);
      expect(few.seated, hasLength(3));
    });

    test('an infant needs an adult', () async {
      final details = await open(passengers: 2)
        ..add(_infant)
        ..add(_infant);
      expect(details.canAdd(_infant), isFalse);
      details.remove(_adult);
      expect(types(details), [_adult, _infant]);
      expect(details.canRemove(_adult), isFalse);
      expect(details.canRemove(_child), isFalse);
      details.remove(_infant);
      expect(details.canRemove(_infant), isFalse);
    });

    test('are as many as the class has seats', () async {
      final details = await open(seatClass: 'business');
      expect(details.maxSeated, 2);
      details.add(_adult);
      expect(details.canAdd(_adult), isFalse);
      // The other way round, a class without seats for all is not chosen.
      final many = await open(passengers: 3);
      expect(many.canChoose(many.seatMap!.fares.last), isFalse);
      many.selectFare(many.seatMap!.fares.last);
      expect(many.fare!.id, 'economy');
    });

    const passport = {
      'full_name': 'Salem Ali',
      'date_of_birth': '1990-04-12',
      'gender': 'M',
      'nationality': 'Libyan',
      'passport_number': 'YA1234567',
      'passport_issuing_country': 'LY',
      'passport_expiry': '2031-01-01',
    };

    test('the saved passport fills the first one by itself', () async {
      bookings.onPassport =
          ApiResult.success(PassportProfile.fromJson(passport));
      final details = await open(passengers: 2);
      final traveler = details.travelers.first;
      expect(traveler.details.name, 'Salem Ali');
      expect(traveler.details.passportNumber, 'YA1234567');
      expect(traveler.details.nationality, 'Libyan');
      expect(traveler.details.passportIssuingCountry, 'LY');
      expect(traveler.details.email, 'a@example.com');
      expect(traveler.isOpen, isFalse);
      expect(details.travelers.last.details.passportNumber, '');
      expect(details.offersSavedPassport, isFalse);

      // For somebody else, and back again.
      details.update(traveler, traveler.details.copyWith(name: 'Mona Ali'));
      expect(details.offersSavedPassport, isTrue);
      details.useSavedPassport();
      expect(traveler.details.name, 'Salem Ali');
      expect(traveler.isOpen, isTrue);
      expect(details.offersSavedPassport, isFalse);
    });

    test('a chosen seat does not keep the passport away', () async {
      bookings.onPassport =
          ApiResult.success(PassportProfile.fromJson(passport));
      final details = create();
      final traveler = details.travelers.single;
      details.update(traveler, traveler.details.copyWith(seat: '2A'));
      await details.start(onSeatLost: () {});
      expect(traveler.details.passportNumber, 'YA1234567');
      expect(traveler.details.seat, '2A');
      expect(details.offersSavedPassport, isFalse);
    });

    test('what was typed before the passport came stays', () async {
      bookings.onPassport =
          ApiResult.success(PassportProfile.fromJson(passport));
      final details = create();
      final traveler = details.travelers.single;
      details.update(traveler, traveler.details.copyWith(name: 'Mona Ali'));
      await details.start(onSeatLost: () {});
      expect(traveler.details.name, 'Mona Ali');
      expect(traveler.details.passportNumber, '');
      expect(details.offersSavedPassport, isTrue);
    });

    test('a passport with something to correct is shown', () async {
      for (final wrong in [
        {'passport_expiry': '2026-01-01'},
        {'gender': 'X'},
      ]) {
        bookings.onPassport = ApiResult.success(
            PassportProfile.fromJson({...passport, ...wrong, 'full_name': ''}));
        final details = await open();
        expect(details.travelers.single.isOpen, isTrue, reason: '$wrong');
        // The name of the account stays.
        expect(details.travelers.single.details.name, 'Salem');
      }
    });

    test('a passport without a number is not offered', () async {
      bookings.onPassport = ApiResult.success(
          PassportProfile.fromJson(const {'full_name': 'Salem Ali'}));
      expect((await open()).offersSavedPassport, isFalse);
    });

    test('the passport lasts until the way back', () {
      final details = create(returnDate: DateTime(2031, 1, 2));
      fill(details);
      final traveler = details.travelers.single;
      expect(details.problemOf(traveler, TravelerField.passportExpiry),
          TravelerProblem.expired);
    });
  });

  group('seats', () {
    test('are read when the page opens', () async {
      final answer = Completer<ApiResult<FlightSeatMap>>();
      bookings.onSeats = () => answer.future;
      final details = create();
      expect(details.isLoading, isTrue);
      final started = details.start(onSeatLost: () {});
      expect(details.isRefreshing, isTrue);
      answer.complete(ApiResult.success(cabins()));
      await started;
      expect(details.isLoading, isFalse);
      expect(details.isRefreshing, isFalse);
      expect(details.fare!.id, 'economy');
      expect(details.cabin!.id, 'front');
      expect(bookings.calls, ['seats 81']);
    });

    test('in the class that was searched', () async {
      expect((await open(seatClass: 'Business')).fare!.id, 'business');
      expect((await open(seatClass: 'first')).fare!.id, 'economy');
    });

    testWidgets('and every half minute', (tester) async {
      final details = FlightDetailsViewModel(
          (flight: flight('81'), search: search()),
          bookings: bookings);
      unawaited(details.start(onSeatLost: () {}));
      await tester.pump(const Duration(seconds: 61));
      expect(bookings.calls, ['seats 81', 'seats 81', 'seats 81']);
      details.dispose();
      await tester.pump(const Duration(minutes: 1));
      expect(bookings.calls, hasLength(3));
    });

    test('a flight that is not listed here has none', () async {
      final details = create(
          chosen: flight('x', {'id': 'amadeus-7', 'partner_listing_id': null}));
      await details.start(onSeatLost: () {});
      expect(details.hasSeatError, isTrue);
      expect(details.isLoading, isFalse);
      expect(bookings.calls, isEmpty);
    });

    test('the seats stay when they cannot be read again', () async {
      final details = await open()
        ..tapSeat('1A');
      bookings.onSeats = () async => ApiResult.failure('offline');
      await details.loadSeats();
      expect(details.hasSeatError, isTrue);
      expect(details.seatMap, isNotNull);
      expect(seats(details), ['1A']);
      bookings.onSeats = () async => ApiResult.success(cabins());
      await details.loadSeats();
      expect(details.hasSeatError, isFalse);
    });

    test('a tap chooses for one traveler after the other', () async {
      final details = await open(passengers: 2);
      expect(details.tapSeat('1B'), isFalse); // taken
      expect(details.tapSeat('1A'), isTrue);
      expect(details.activeSeat, 1);
      details.tapSeat('2A');
      expect(seats(details), ['1A', '2A']);
      expect(details.activeSeat, 1);
      // The seat of the other traveler changes hands.
      details.tapSeat('1A');
      expect(seats(details), [null, '1A']);
      expect(details.activeSeat, 0);
      details
        ..chooseSeatFor(1)
        ..tapSeat('1A');
      expect(seats(details), [null, null]);
    });

    test('the active traveler is one that is still there', () async {
      final details = await open(passengers: 2)
        ..chooseSeatFor(1)
        ..remove(_adult);
      expect(details.activeSeat, 0);
    });

    test('a seat that somebody else took is told', () async {
      final details = await open(passengers: 2)
        ..tapSeat('1A')
        ..tapSeat('1C');
      bookings.onSeats =
          () async => ApiResult.success(cabins(occupied: {'1A'}));
      await details.loadSeats();
      expect(seats(details), [null, '1C']);
      expect(lost, 1);
      expect(details.takenSeats, {'1A'});
    });

    test('extras that are no longer offered are dropped', () async {
      final details = await open()
        ..setExtra('extra_baggage', true)
        ..setExtra('flexible_ticket', true)
        ..setExtra('flexible_ticket', false);
      expect(details.extras, {'extra_baggage'});
      bookings.onSeats = () async => ApiResult.success(cabins(extras: {}));
      await details.loadSeats();
      expect(details.extras, isEmpty);
    });

    test('the cabin changes', () async {
      final details = await open();
      details.selectCabin(details.seatMap!.cabins.last);
      expect(details.cabin!.id, 'back');
    });
  });

  group('price', () {
    test('has fares, seats with legroom, extras, taxes and the fee', () async {
      final details = await open(passengers: 2)
        ..add(_infant)
        ..setExtra('extra_baggage', true)
        ..tapSeat('4A');
      final prices = details.prices;
      expect(prices.fares, 276);
      expect(prices.seats, 22);
      expect(prices.extras, 18);
      expect(prices.taxes, closeTo(316 * .12, 0.0001));
      expect(prices.fee, 8);
      expect(details.charge, (amount: 361.92, currency: 'USD'));
    });

    test('follows the currency of the customer', () async {
      final details = await open();
      var told = 0;
      details.addListener(() => told++);
      await CurrencyService.instance.selectCode('LYD');
      expect(told, greaterThan(0));
      expect(details.charge.currency, 'LYD');
      expect(details.charge.amount, greaterThan(162.56));
    });
  });

  group('to the payment', () {
    test('first the travelers, then the seats', () async {
      final details = await open(passengers: 2);
      details.toggle(details.travelers.last);
      expect(details.hasSubmitted, isFalse);
      expect(details.check(), FlightDetailsStep.travelers);
      expect(details.hasSubmitted, isTrue);
      expect(details.firstProblem,
          (details.travelers.first, TravelerField.dateOfBirth));
      expect(details.travelers.every((traveler) => traveler.isOpen), isTrue);
      expect(details.isSeatMissing, isFalse);

      fill(details);
      details.tapSeat('1A');
      details.chooseSeatFor(0);
      expect(details.firstProblem, isNull);
      expect(details.check(), FlightDetailsStep.seats);
      expect(details.isSeatMissing, isTrue);
      expect(details.activeSeat, 1);

      details.tapSeat('1C');
      expect(details.isSeatMissing, isFalse);
      expect(details.check(), FlightDetailsStep.payment);
    });

    test('not without the seats of the flight', () async {
      bookings.onSeats = () async => ApiResult.failure('offline');
      final details = await open();
      fill(details);
      expect(details.check(), FlightDetailsStep.seats);
      expect(details.isSeatMissing, isTrue);
    });
  });

  group('payment', () {
    late FakeCheckout checkout;
    setUp(() => checkout = FakeCheckout());

    Future<FlightDetailsViewModel> ready() async {
      final details = await open(passengers: 2, seatClass: 'business');
      fill(details);
      details
        ..setExtra('flexible_ticket', true)
        ..setExtra('extra_baggage', true)
        ..tapSeat('2A')
        ..tapSeat('1A');
      bookings.calls.clear();
      return details;
    }

    test('holds the seats and pays for them', () async {
      final details = await ready();
      final result = await details.pay(checkout.call);
      expect(result.outcome, FlightPaymentOutcome.paid);
      expect(bookings.calls, ['free', 'hold 81 [1A, 2A]']);
      expect(checkout.asked, ['${details.charge.amount} USD ZT 81 · 2']);
      final draft = result.draft!;
      expect(draft.seats, ['1A', '2A']);
      expect(draft.seatClass, 'business');
      expect(draft.extras, ['extra_baggage', 'flexible_ticket']);
      expect(draft.passengerCount, 2);
      expect(draft.travelers.first.seat, '2A');
      expect(draft.totalPrice, details.charge.amount);
      expect(draft.currencyCode, 'USD');
      expect(draft.paymentAttemptId, 7);
      // The page is about to change: nothing is paid twice.
      expect(details.isSubmitting, isTrue);
      expect((await details.pay(checkout.call)).outcome,
          FlightPaymentOutcome.busy);
      expect(checkout.asked, hasLength(1));
    });

    test('is not taken when the customer flies elsewhere', () async {
      final details = await ready();
      bookings.free = ApiResult.success(false);
      expect((await details.pay(checkout.call)).outcome,
          FlightPaymentOutcome.conflict);
      bookings.free = ApiResult.failure('offline');
      final result = await details.pay(checkout.call);
      expect(result.outcome, FlightPaymentOutcome.unverified);
      expect(result.error, 'offline');
      expect(details.isSubmitting, isFalse);
      expect(bookings.calls, ['free', 'free']);
    });

    test('is not taken when the seats are gone', () async {
      final details = await ready();
      bookings
        ..held = ApiResult.failure('taken')
        ..onSeats = () async => ApiResult.success(cabins(occupied: {'2A'}));
      final result = await details.pay(checkout.call);
      expect(result.outcome, FlightPaymentOutcome.seatsGone);
      expect(result.error, 'taken');
      expect(checkout.asked, isEmpty);
      await pumpEventQueue();
      expect(bookings.calls, ['free', 'hold 81 [1A, 2A]', 'seats 81']);
      expect(lost, 1);
      expect((await details.pay(checkout.call)).outcome,
          FlightPaymentOutcome.seatsMissing);
    });

    test('gives the seats back when nothing was paid', () async {
      final details = await ready();
      checkout.receipt = null;
      expect((await details.pay(checkout.call)).outcome,
          FlightPaymentOutcome.unpaid);
      await pumpEventQueue();
      expect(bookings.calls,
          ['free', 'hold 81 [1A, 2A]', 'release 81', 'seats 81']);
      expect(details.isSubmitting, isFalse);

      checkout.receipt = const PaymentAttemptReceipt(
          attemptId: 8, paid: false, status: 'failed');
      bookings.released = ApiResult.failure('offline');
      final result = await details.pay(checkout.call);
      expect(result.outcome, FlightPaymentOutcome.stillHeld);
      expect(result.error, 'offline');
    });

    test('the held seats are not lost while paying', () async {
      final details = await ready();
      final paying = Completer<PaymentAttemptReceipt?>();
      final payment = details.pay(({
        required charge,
        required description,
        required reference,
      }) =>
          paying.future);
      await pumpEventQueue();
      expect(details.takenSeats, {'1B'});
      // Nothing is read in between.
      await details.loadSeats();
      expect(bookings.calls, isNot(contains('seats 81')));
      paying.complete(null);
      await payment;
      expect(seats(details), ['2A', '1A']);
    });

    test('needs enough seats in the class', () async {
      final details = await ready();
      bookings.onSeats = () async => ApiResult.success(cabins(economySeats: 1));
      await details.loadSeats();
      details.selectFare(details.seatMap!.fares.first);
      expect(details.fare!.id, 'business');

      final economy = await open(passengers: 2);
      fill(economy);
      economy
        ..tapSeat('1A')
        ..tapSeat('2A');
      await economy.loadSeats();
      expect((await economy.pay(checkout.call)).outcome,
          FlightPaymentOutcome.classFull);
    });

    test('stops when the page is closed', () async {
      final details = FlightDetailsViewModel(
          (flight: flight('81'), search: search()),
          bookings: bookings);
      await details.start(onSeatLost: () {});
      fill(details);
      details.tapSeat('1A');
      final payment = details.pay(checkout.call);
      details.dispose();
      await payment;
      expect(checkout.asked, isEmpty);
      expect(bookings.calls, isNot(contains('hold 81 [1A]')));
    });
  });

  test('a pull reads the seats again', () async {
    final bookings = FakeFlightBookingRepository();
    final page = FlightDetailsViewModel(
        (flight: flight('81'), search: search()),
        bookings: bookings);
    addTearDown(page.dispose);
    await page.loadSeats();
    expect(await page.refresh(), isTrue);
    expect(bookings.calls, ['seats 81', 'seats 81']);
    bookings.onSeats = () async => ApiResult.failure('offline');
    expect(await page.refresh(), isFalse);
    expect(page.seatMap, isNotNull);
  });
}
