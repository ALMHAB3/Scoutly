import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/booking/paid_request.dart';
import 'package:scoutly/core/services/kept_payments.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final kept = KeptPayments.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    kept
      ..clear()
      ..paid('hotel', 31);
  });
  tearDown(kept.clear);

  Never refuse(Object? body) {
    final request = RequestOptions(path: '/bookings');
    throw DioException.badResponse(
      statusCode: 409,
      requestOptions: request,
      response: Response(requestOptions: request, statusCode: 409, data: body),
    );
  }

  test('a payment is used up by what it paid for', () async {
    final result = await paidRequest(31, (_) async => 'booked');
    expect(result.data, 'booked');
    expect(kept.holds(31), isFalse);
  });

  test('an answer that does not settle it keeps the payment', () async {
    final result =
        await paidRequest(31, (_) async => false, settles: (paid) => paid);
    expect(result.data, isFalse);
    expect(kept.holds(31), isTrue);
  });

  test('a refused booking keeps the payment', () async {
    final result = await paidRequest(
        31, (_) async => refuse({'message': 'HOTEL_SOLD_OUT'}));
    expect(result.isFailure, isTrue);
    expect(kept.holds(31), isTrue);
  });

  for (final reason in [
    'Payment attempt is already linked',
    'PAYMENT_ATTEMPT_FAILED',
  ]) {
    test('a payment refused with "$reason" is not offered again', () async {
      final result =
          await paidRequest(31, (_) async => refuse({'message': reason}));
      expect(result.isFailure, isTrue);
      expect(kept.holds(31), isFalse);
    });
  }

  test('other payments stay', () async {
    await paidRequest(7, (_) async => 'booked');
    await paidRequest(null, (_) async => 'booked');
    expect(kept.holds(31), isTrue);
  });
}
