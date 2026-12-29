import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:scoutly/features/requests/view_models/my_trip_requests_view_model.dart';
import 'package:scoutly/features/requests/view_models/trip_request_view_model.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:scoutly/models/travel_package_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  late FakeTrips trips;
  setUp(() => trips = FakeTrips());

  group('asking for an offer', () {
    final offer = TravelPackage.fromJson({
      'id': 'ghadames',
      'title': 'Ghadames',
      'hotel_price_per_night': 100,
      'duration_nights': 2,
    });
    late TripRequestViewModel request;
    setUp(() => request = TripRequestViewModel(offer, trips: trips));

    test('starts with one person and the phone of the account', () {
      expect(request.travelers, 1);
      expect(request.customerPhone, '0911234567');
      expect(request.total, 200);
      request.travelers = 3;
      expect(request.total, 600);
    });

    test('is not sent without a date', () async {
      expect(request.startMissing, isFalse, reason: 'not before trying');
      await request.send(phone: '0911234567', note: '');
      expect(request.startMissing, isTrue);
      expect(trips.calls, isEmpty);
      request.start = DateTime(2027, 1, 20);
      expect(request.startMissing, isFalse);
    });

    test('is not sent without a valid phone', () async {
      request.start = DateTime(2027, 1, 20);
      for (final phone in ['', '123', 'call me']) {
        expect(TripRequestViewModel.isValidPhone(phone), isFalse);
        await request.send(phone: phone, note: '');
      }
      expect(trips.calls, isEmpty);
      expect(TripRequestViewModel.isValidPhone(' +218 91 1234567 '), isTrue);
    });

    test('is sent as entered', () async {
      request
        ..start = DateTime(2027, 1, 20)
        ..travelers = 2;
      final sending = request.send(phone: ' 0911234567 ', note: ' window ');
      expect(request.isSending, isTrue);
      await sending;
      expect(trips.calls, [
        ('send', 'ghadames', DateTime(2027, 1, 20), 2, '0911234567', 'window')
      ]);
      expect(request.isSending, isFalse);
      expect(request.isSent, isTrue);
      expect(request.error, isNull);
    });

    test('says why it was refused and can be sent again', () async {
      request.start = DateTime(2027, 1, 20);
      trips.sent = ApiResult.failure('Already waiting');
      await request.send(phone: '0911234567', note: '');
      expect(request.isSent, isFalse);
      expect(request.error, 'Already waiting');
      trips.sent = ApiResult.success();
      await request.send(phone: '0911234567', note: '');
      expect(request.isSent, isTrue);
      expect(request.error, isNull);
    });
  });

  group('paying for an approved request', () {
    late MyTripRequestsViewModel requests;
    final charged = <(double, String)>[];
    PaymentAttemptReceipt? receipt;

    Future<PaymentAttemptReceipt?> checkout(double amount, String currency) {
      charged.add((amount, currency));
      return Future.value(receipt);
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await CurrencyService.instance.selectCode('USD');
      charged.clear();
      receipt = const PaymentAttemptReceipt(
          attemptId: 31, paid: true, status: 'success');
      requests = MyTripRequestsViewModel(trips: trips);
    });

    test('charges the total and settles the request once', () async {
      trips.settled.addAll([ApiResult.success(false), ApiResult.success(true)]);
      final paying = requests.pay(trip(), checkout: checkout);
      expect(requests.isPaying(7), isTrue);
      expect(requests.isPaying(8), isFalse);
      expect(await requests.pay(trip(), checkout: checkout), isNull,
          reason: 'a second tap does nothing');
      final result = await paying;
      expect(result?.outcome, PayOutcome.paid);
      expect(charged, [(400.0, 'USD')]);
      await pumpEventQueue();
      expect(trips.calls, [('settle', 7, null), ('settle', 7, 31), 'mine']);
      expect(requests.isPaying(7), isFalse);
    });

    test('charges in the currency the customer chose', () async {
      await CurrencyService.instance.selectCode('LYD');
      addTearDown(() => CurrencyService.instance.selectCode('USD'));
      trips.settled.addAll([ApiResult.success(false), ApiResult.success(true)]);
      await requests.pay(trip(), checkout: checkout);
      final expected = CurrencyService.instance.convertFrom(400, 'USD')!;
      expect(charged.single.$2, 'LYD');
      expect(charged.single.$1, closeTo(expected, 0.001));
    });

    test('does not ask again for a payment the server has', () async {
      trips.settled.add(ApiResult.success(true));
      final result = await requests.pay(trip(), checkout: checkout);
      expect(result?.outcome, PayOutcome.paid);
      expect(charged, isEmpty);
    });

    test('charges nothing when the server cannot be asked first', () async {
      trips.settled.add(ApiResult.failure('No connection'));
      final result = await requests.pay(trip(), checkout: checkout);
      expect(result?.outcome, PayOutcome.failed);
      expect(result?.error, 'No connection');
      expect(result?.attemptId, isNull);
      expect(charged, isEmpty);
      expect(requests.isPaying(7), isFalse);
    });

    for (final (name, answer) in [
      ('left', null),
      (
        'refused',
        const PaymentAttemptReceipt(
            attemptId: 30, paid: false, status: 'failed')
      ),
    ]) {
      test('a checkout that was $name leaves the request unpaid', () async {
        receipt = answer;
        trips.settled.add(ApiResult.success(false));
        final result = await requests.pay(trip(), checkout: checkout);
        expect(result?.outcome, PayOutcome.unpaid);
        expect(trips.calls, [('settle', 7, null)]);
        expect(requests.isPaying(7), isFalse);
      });
    }

    test('names the payment when the request could not be settled', () async {
      trips.settled
          .addAll([ApiResult.success(false), ApiResult.failure('Busy')]);
      final result = await requests.pay(trip(), checkout: checkout);
      expect(result?.outcome, PayOutcome.failed);
      expect(result?.error, 'Busy');
      expect(result?.attemptId, 31, reason: 'so the customer hears it is kept');
    });

    test('a checkout that breaks does not lock the button', () async {
      trips.settled.add(ApiResult.success(false));
      await expectLater(
          requests.pay(trip(), checkout: (_, __) => throw StateError('x')),
          throwsStateError);
      expect(requests.isPaying(7), isFalse);
    });

    test('closing the screen while paying is harmless', () async {
      trips.settled.addAll([ApiResult.success(false), ApiResult.success(true)]);
      final paying = requests.pay(trip(), checkout: checkout);
      requests.dispose();
      await paying;
      await pumpEventQueue();
    });
  });
}
