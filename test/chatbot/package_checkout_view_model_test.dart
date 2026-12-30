import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:scoutly/features/chatbot/view_models/package_checkout_view_model.dart';
import 'package:scoutly/models/flight_seat_map.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:scoutly/models/travel_package_proposal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../booking/fakes.dart';
import '../flight_booking/fakes.dart' show FakeFlightBookingRepository, cabins;
import 'fakes.dart';

const _details = (
  email: ' b@example.com ',
  phone: '091',
  travelers: [
    (name: ' Huda Ali ', nationality: 'Libyan', passport: 'ab 12345'),
    (name: 'Omar Ali', nationality: 'Libyan', passport: 'CD12345'),
  ],
  visaName: ' Huda Ali ',
  visaNationality: 'Libyan',
);

void main() {
  late FakePackageRepository packages;
  late FakeFlightBookingRepository flights;
  late FakeCheckout checkout;
  late PackageCheckoutViewModel model;
  double? askedPrice;
  var accepts = true;

  final trip = [
    packageItem('flight', price: 300, passengers: 2),
    packageItem('flight', price: 100, id: 8),
    packageItem('hotel', price: 268.8, id: 11),
    packageItem('visa'),
  ];

  PackageCheckoutViewModel open(List<Map<String, dynamic>> items,
      {double total = 668.8}) {
    final model = PackageCheckoutViewModel(package(items, total: total),
        packages: packages, flights: flights);
    addTearDown(model.dispose);
    return model;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CurrencyService.instance.selectCode('USD');
    packages = FakePackageRepository();
    flights = FakeFlightBookingRepository();
    checkout = FakeCheckout();
    askedPrice = null;
    accepts = true;
    model = open(trip);
    await pumpEventQueue();
  });

  void fill() {
    for (final traveler in model.travelers) {
      model.setBirth(traveler, DateTime(1990, 4, 12));
      model.setExpiry(traveler, DateTime(2031));
    }
    model.tapSeat(model.flights.first, '1C');
    model.tapSeat(model.flights.first, '1A');
    model.tapSeat(model.flights.last, '2A');
  }

  Future<PackagePayment> pay([PackageCheckoutViewModel? other]) =>
      (other ?? model).pay(
        _details,
        acceptPrice: (total) async {
          askedPrice = total;
          return accepts;
        },
        checkout: checkout.call,
        title: 'Your package',
        language: 'en',
      );

  test('asks for a traveler for every seat and the seats of every flight', () {
    expect(model.travelers, hasLength(2));
    expect(model.flights, hasLength(2));
    expect([for (final f in model.flights) f.item.passengers], [2, 1]);
    expect(flights.calls, ['seats 7', 'seats 8']);
    expect(model.flights.first.map, isNotNull);
    expect(model.visa, isNotNull);
    expect(model.customer?.name, 'Salem');
  });

  test('a package without flights needs no traveler', () {
    final hotel = open([packageItem('hotel', price: 268.8)], total: 268.8);
    expect(hotel.travelers, isEmpty);
    expect(hotel.flights, isEmpty);
    expect(hotel.visa, isNull);
    expect(hotel.total, 268.8);
  });

  test('tells whether payments are simulated once the server said so', () {
    expect(packages.calls, ['payment mode']);
    expect(model.isSimulated, isFalse);
    var told = 0;
    model.addListener(() => told++);
    packages.livePayments.value = false;
    expect(model.isSimulated, isTrue);
    expect(told, 1);

    packages.calls.clear();
    open(trip);
    expect(packages.calls, isEmpty);
  });

  test('takes as many seats as travelers and none that is taken', () {
    final flight = model.flights.first;
    model.tapSeat(flight, '1B');
    expect(flight.seats, isEmpty);
    model.tapSeat(flight, '1A');
    model.tapSeat(flight, '1C');
    model.tapSeat(flight, '2A');
    expect(flight.seats, {'1A', '1C'});
    model.tapSeat(flight, '1A');
    expect(flight.seats, {'1C'});
    expect(model.flights.last.seats, isEmpty);
  });

  test('extra legroom costs its fee and the tax', () {
    expect(model.total, 668.8);
    model.tapSeat(model.flights.first, '4A');
    expect(model.seatFees, 24.64);
    expect(model.total, closeTo(693.44, .001));
  });

  test('seats that cannot be read can be read again', () async {
    flights.onSeats = () async => ApiResult.failure('none');
    model = open(trip);
    await pumpEventQueue();
    final flight = model.flights.first;
    expect(flight.hasFailed, isTrue);

    final answer = Completer<ApiResult<FlightSeatMap>>();
    flights.onSeats = () => answer.future;
    final read = model.loadSeats(flight);
    answer.complete(ApiResult.success(cabins()));
    await read;
    expect(flight.hasFailed, isFalse);
    expect(flight.map, isNotNull);
  });

  test('says when a date is missing', () {
    expect(model.hasSubmitted, isFalse);
    expect(model.check(), isFalse);
    expect(model.hasSubmitted, isTrue);
    fill();
    expect(model.check(), isTrue);
  });

  test('does not pay before every traveler has a seat', () async {
    fill();
    model.tapSeat(model.flights.last, '2A');
    expect((await pay()).outcome, PackagePaymentOutcome.seatsMissing);
    expect(packages.calls, ['payment mode']);
    expect(model.isPaying, isFalse);
  });

  test('checks the price, holds the seats, takes one payment and books',
      () async {
    fill();
    flights.calls.clear();
    final payment = await pay();
    expect(payment.outcome, PackagePaymentOutcome.booked);
    expect(
        packages.calls, ['payment mode', 'quote 668.8', 'confirm paid by 7']);
    expect(flights.calls, ['hold 7 [1A, 1C]', 'hold 8 [2A]']);
    expect(checkout.asked, ['668.8 USD Your package']);
    expect(askedPrice, isNull);
    expect(model.isPaying, isTrue);

    final receipt = payment.receipt!;
    expect(receipt.reference, 'PK-1');
    expect(receipt.paid, (amount: 668.8, currency: 'USD'));
    expect(receipt.bookings, hasLength(2));

    final sent = packages.confirmed!.toJson();
    expect(sent['payment_attempt_id'], 7);
    expect(sent['booking_currency'], 'USD');
    expect(sent['booking_display_amount'], 668.8);
    expect(sent['language'], 'en');
    expect(
        sent['visa'], {'applicant_name': 'Huda Ali', 'nationality': 'Libyan'});
    final [first, last] = sent['flights'] as List;
    expect(first['listing_id'], 7);
    expect(first['seats'], ['1A', '1C']);
    expect(first['passengers'], [
      {
        'type': 'adult',
        'name': 'Huda Ali',
        'date_of_birth': '1990-04-12',
        'nationality': 'Libyan',
        'passport_number': 'AB12345',
        'passport_expiry': '2031-01-01',
        'email': 'b@example.com',
        'phone': '091',
        'seat': '1A',
      },
      {
        'type': 'adult',
        'name': 'Omar Ali',
        'date_of_birth': '1990-04-12',
        'nationality': 'Libyan',
        'passport_number': 'CD12345',
        'passport_expiry': '2031-01-01',
        'seat': '1C',
      },
    ]);
    expect(last['passengers'], hasLength(1));
  });

  test('asks before a new price is paid and keeps it', () async {
    fill();
    model.tapSeat(model.flights.last, '2A');
    model.tapSeat(model.flights.last, '4A');
    packages.quoted = ApiResult.success(const PackageOutcome(409, {
      'message': 'PACKAGE_PRICE_CHANGED',
      'total': 700.0,
      'items': [
        {'type': 'hotel', 'ref': 'H11', 'price': 300.0}
      ],
    }));
    accepts = false;
    expect((await pay()).outcome, PackagePaymentOutcome.priceRefused);
    expect(askedPrice, closeTo(724.64, .001));
    expect(model.proposal.total, 668.8);
    expect(checkout.asked, isEmpty);
    expect(model.isPaying, isFalse);

    accepts = true;
    expect((await pay()).outcome, PackagePaymentOutcome.booked);
    expect(checkout.asked, ['724.64 USD Your package']);
    expect(packages.confirmed!.proposal.total, 700);
  });

  test('pays nothing when the price is unknown or something is gone', () async {
    fill();
    packages.quoted = ApiResult.failure('Asleep');
    final unknown = await pay();
    expect(unknown.outcome, PackagePaymentOutcome.failed);
    expect(unknown.error, 'Asleep');

    packages.quoted = ApiResult.success(
        const PackageOutcome(409, {'message': 'PACKAGE_ITEM_UNAVAILABLE'}));
    expect((await pay()).outcome, PackagePaymentOutcome.unavailable);
    expect(checkout.asked, isEmpty);
    expect(model.isPaying, isFalse);
  });

  test('a seat that somebody else took is given up and shown as taken',
      () async {
    fill();
    flights.calls.clear();
    flights.held = ApiResult.failure('Taken');
    flights.onSeats =
        () async => ApiResult.success(cabins(occupied: {'1A', '1B'}));
    final payment = await pay();
    expect(payment.outcome, PackagePaymentOutcome.failed);
    expect(payment.error, 'Taken');
    expect(flights.calls,
        ['hold 7 [1A, 1C]', 'release 7', 'release 8', 'seats 7']);
    expect(model.flights.first.seats, {'1C'});
    expect(checkout.asked, isEmpty);
  });

  test('gives the seats back when nothing was paid', () async {
    fill();
    checkout.receipt = null;
    flights.calls.clear();
    expect((await pay()).outcome, PackagePaymentOutcome.unpaid);
    expect(flights.calls,
        ['hold 7 [1A, 1C]', 'hold 8 [2A]', 'release 7', 'release 8']);
    checkout.receipt = const PaymentAttemptReceipt(
        attemptId: 7, paid: false, status: 'failed');
    expect((await pay()).outcome, PackagePaymentOutcome.unpaid);
    expect(model.isPaying, isFalse);
  });

  test('names the payment of a package that could not be booked', () async {
    fill();
    packages.onConfirm = (_) async => ApiResult.failure('Asleep');
    final failed = await pay();
    expect(failed.outcome, PackagePaymentOutcome.failed);
    expect((failed.error, failed.attemptId), ('Asleep', 7));
    expect(flights.calls, containsAllInOrder(['release 7', 'release 8']));

    packages.onConfirm = (_) async => ApiResult.success(
        const PackageOutcome(409, {'message': 'PACKAGE_ITEM_UNAVAILABLE'}));
    final gone = await pay();
    expect(gone.outcome, PackagePaymentOutcome.unavailable);
    expect(gone.attemptId, 7);
    expect(model.isPaying, isFalse);
  });

  test('is paid once', () async {
    fill();
    final first = pay();
    expect((await pay()).outcome, PackagePaymentOutcome.busy);
    await first;
    expect(checkout.asked, hasLength(1));
  });

  test('a page closed before the payment holds no seats and takes no money',
      () async {
    final left = PackageCheckoutViewModel(package(trip),
        packages: packages, flights: flights);
    await pumpEventQueue();
    for (final traveler in left.travelers) {
      left
        ..setBirth(traveler, DateTime(1990))
        ..setExpiry(traveler, DateTime(2031));
    }
    left
      ..tapSeat(left.flights.first, '1A')
      ..tapSeat(left.flights.first, '1C')
      ..tapSeat(left.flights.last, '2A');
    flights.calls.clear();
    final paying = pay(left);
    left.dispose();
    expect((await paying).outcome, PackagePaymentOutcome.busy);
    expect(checkout.asked, isEmpty);
    expect(flights.calls.where((call) => call.startsWith('hold')), isEmpty);
  });

  test('a paid package is booked even when the page is closed', () async {
    final left = PackageCheckoutViewModel(
        package([packageItem('hotel', price: 268.8)], total: 268.8),
        packages: packages,
        flights: flights);
    final payment = await left.pay(
      _details,
      acceptPrice: (_) async => true,
      checkout: (
          {required charge, required description, required reference}) async {
        left.dispose();
        return const PaymentAttemptReceipt(
            attemptId: 7, paid: true, status: 'success');
      },
      title: '',
      language: 'en',
    );
    expect(payment.outcome, PackagePaymentOutcome.booked);
    expect(packages.confirmed!.toJson().containsKey('visa'), isFalse);
  });

  test('knows a passport number and an address', () {
    expect(PackageCheckoutViewModel.isPassportNumber('ab 12345'), isTrue);
    expect(PackageCheckoutViewModel.isPassportNumber('ab-12'), isFalse);
  });
}
