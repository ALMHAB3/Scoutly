import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/booking/booking_desk.dart';
import 'package:scoutly/core/booking/charge.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

BookingModel _booking([String reference = 'ZT-C-1']) => BookingModel(
      id: '1',
      type: BookingType.car,
      title: 'Kia Rio',
      subtitle: 'Tripoli',
      date: DateTime(2027, 1, 1),
      endDate: DateTime(2027, 1, 3),
      price: 90,
      refCode: reference,
    );

void main() {
  late FakeBookingRepository bookings;
  final checkouts = <String>[];

  Checkout paying(PaymentAttemptReceipt? receipt) =>
      ({required charge, required description, required reference}) async {
        checkouts.add('${charge.amount} ${charge.currency} '
            '$description $reference');
        return receipt;
      };
  final paid = paying(
      const PaymentAttemptReceipt(attemptId: 7, paid: true, status: 'success'));

  Future<BookingResult> book(Checkout checkout, {Charge? charge}) =>
      BookingDesk(bookings: bookings).book(
        _booking(),
        charge: charge,
        checkout: checkout,
        confirmedTitle: 'Booked',
      );

  setUp(() {
    bookings = FakeBookingRepository();
    checkouts.clear();
  });

  const charge = (amount: 585.5, currency: 'LYD');

  test('asks whether the dates are free, takes the payment, then books',
      () async {
    final result = await book(paid, charge: charge);

    expect(result.outcome, BookingOutcome.booked);
    expect(result.reference, 'ZT-C-1');
    expect(checkouts, ['585.5 LYD Kia Rio ZT-C-1']);
    expect(bookings.calls, [
      'free',
      'create paid by 7',
      'announce Booked: Kia Rio ZT-C-1',
    ]);
  });

  test('something free of charge is booked without a payment', () async {
    final result = await book(paid);

    expect(result.outcome, BookingOutcome.booked);
    expect(checkouts, isEmpty);
    expect(bookings.calls[1], 'create paid by null');
  });

  test('takes over the reference the server gave', () async {
    bookings.answer = ApiResult.success(_booking('SRV-9'));

    expect((await book(paid, charge: charge)).reference, 'SRV-9');
  });

  test('keeps its own reference when the server gives none', () async {
    bookings.answer = ApiResult.success(_booking(''));

    expect((await book(paid, charge: charge)).reference, 'ZT-C-1');
  });

  test('takes no payment for dates that are taken', () async {
    bookings.free = ApiResult.success(false);

    final result = await book(paid, charge: charge);

    expect(result.outcome, BookingOutcome.taken);
    expect(checkouts, isEmpty);
    expect(bookings.calls, ['free']);
  });

  test('takes no payment when the dates could not be checked', () async {
    bookings.free = ApiResult.failure('no connection');

    final result = await book(paid, charge: charge);

    expect(result.outcome, BookingOutcome.failed);
    expect(result.error, 'no connection');
    expect(result.attemptId, isNull);
    expect(checkouts, isEmpty);
  });

  for (final (name, receipt) in [
    ('left', null),
    (
      'refused',
      const PaymentAttemptReceipt(attemptId: 8, paid: false, status: 'failed')
    ),
  ]) {
    test('books nothing when the payment was $name', () async {
      final result = await book(paying(receipt), charge: charge);

      expect(result.outcome, BookingOutcome.unpaid);
      expect(bookings.calls, ['free']);
    });
  }

  test('a failed booking names the payment that was made for it', () async {
    bookings.answer = ApiResult.failure('refused');

    final result = await book(paid, charge: charge);

    expect(result.outcome, BookingOutcome.failed);
    expect(result.error, 'refused');
    expect(result.attemptId, 7);
    expect(bookings.calls, hasLength(2));
  });

  test('saving runs inside what the screen shows meanwhile', () async {
    final steps = <String>[];
    await BookingDesk(bookings: bookings).book(
      _booking(),
      checkout: paid,
      confirmedTitle: 'Booked',
      saving: <T>(save) async {
        steps.add('shown after ${bookings.calls.length}');
        final result = await save();
        steps.add('hidden after ${bookings.calls.length}');
        return result;
      },
    );

    expect(steps, ['shown after 1', 'hidden after 2']);
  });

  test('a reference names the kind of booking', () {
    expect(newBookingReference('H'), matches(RegExp(r'^ZT-H-\d{8}$')));
  });

  group('charge', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    tearDown(() => CurrencyService.instance.selectCode('USD'));

    test('is in dollars for a customer who pays in dollars', () {
      expect(customerCharge(90.456), (amount: 90.46, currency: 'USD'));
    });

    test('is converted and rounded to the minor units of the currency',
        () async {
      await CurrencyService.instance.selectCode('LYD');
      final expected = CurrencyService.instance.convertFrom(90.456, 'USD')!;

      final charge = customerCharge(90.456);

      expect(charge.currency, 'LYD');
      expect(charge.amount, double.parse(expected.toStringAsFixed(3)));
    });

    test('stays in its own currency without a rate', () {
      expect(customerCharge(12, from: 'xyz'), (amount: 12, currency: 'XYZ'));
    });
  });
}
