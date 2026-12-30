import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/kept_payments.dart';
import 'package:scoutly/features/payment/view_models/payment_desk.dart';
import 'package:scoutly/models/payment_session.dart';

import 'fakes.dart';

const Purchase _hotel = (
  amount: 120,
  currencyCode: 'lyd',
  description: 'Hotel',
  reference: 'r1',
  tripRequestId: null,
);

void main() {
  late FakePaymentsRepository payments;
  late FakePages pages;
  final kept = KeptPayments.instance;
  final key = KeptPayments.keyFor(
      account: 'aya@example.com',
      description: 'Hotel',
      amount: 120,
      currency: 'LYD');

  setUp(() {
    kept.clear();
    payments = FakePaymentsRepository();
    pages = FakePages();
  });
  tearDown(kept.clear);

  /// Pays, passing the moments in which the desk asks again.
  Future<PaymentResult> pay(WidgetTester tester,
      {Purchase purchase = _hotel}) async {
    PaymentResult? result;
    PaymentDesk(payments: payments)
        .pay(purchase, pages.pages)
        .then((value) => result = value);
    for (var i = 0; i < 40 && result == null; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    return result!;
  }

  group('a real payment', () {
    testWidgets('counts when the server says so', (tester) async {
      final result = await pay(tester);
      expect(result.receipt, paid);
      expect(result.isReused, isFalse);
      expect(kept.paidAttempt(key), 31);
      expect(pages.shown, ['redirect']);
      expect(
          payments.calls, ['methods', 'open 120.0 lyd Hotel r1', 'status s1']);
    });

    testWidgets('does not count because the page says so', (tester) async {
      payments.statuses = [failed];
      expect((await pay(tester)).receipt, isNull);
      expect(kept.paidAttempt(key), isNull);
      expect(kept.openSession(key), isNull);
      expect(kept.outcomeUnknown, isFalse);
    });

    testWidgets('left before paying stays open for the next attempt',
        (tester) async {
      pages.left = null;
      payments.statuses = [pending];
      expect((await pay(tester)).receipt, isNull);
      expect(kept.openSession(key), 's1');
      expect(kept.outcomeUnknown, isFalse);
    });

    testWidgets('is asked for again when the network drops', (tester) async {
      payments.statuses = [null, null, paid];
      expect((await pay(tester)).receipt, paid);
      expect(payments.calls.where((call) => call == 'status s1'), hasLength(3));
    });

    testWidgets('without an answer is neither paid nor unpaid', (tester) async {
      payments.statuses = [null];
      expect((await pay(tester)).receipt, isNull);
      expect(kept.outcomeUnknown, isTrue);
      expect(kept.openSession(key), 's1');
    });

    testWidgets('is remembered when the customer leaves meanwhile',
        (tester) async {
      pages.onPay = () => pages.areOpen = false;
      expect((await pay(tester)).receipt, isNull);
      expect(kept.openSession(key), 's1');
      expect(payments.calls, isNot(contains('status s1')));

      pages.areOpen = true;
      expect((await pay(tester)).receipt?.attemptId, 31);
      expect(payments.calls.where((call) => call.startsWith('open')),
          hasLength(1));
    });
  });

  group('a payment inside the app', () {
    setUp(() {
      pages.takesNative = true;
      payments.opened = ApiResult.success(session(PaymentFlow.native));
    });

    testWidgets('is asked for where the app can take it', (tester) async {
      expect((await pay(tester)).receipt, paid);
      expect(payments.calls, contains('open 120.0 lyd Hotel r1 native'));
      expect(pages.shown, ['native']);
    });

    testWidgets('may reach the server a moment later', (tester) async {
      payments.statuses = [pending, pending, paid];
      expect((await pay(tester)).receipt, paid);
    });

    testWidgets('that is still being confirmed is not charged again',
        (tester) async {
      payments.statuses = [pending];
      expect((await pay(tester)).receipt, isNull);
      expect(kept.outcomeUnknown, isTrue);
      expect(kept.isConfirming(key), isTrue);

      expect((await pay(tester)).receipt, isNull);
      expect(kept.outcomeUnknown, isTrue);
      expect(pages.shown, ['native']);
    });

    testWidgets('that was cancelled can be started again', (tester) async {
      pages.left = false;
      payments.statuses = [pending];
      expect((await pay(tester)).receipt, isNull);
      expect(kept.outcomeUnknown, isFalse);
      await pay(tester);
      expect(pages.shown, ['native', 'native']);
    });
  });

  group('a simulated payment', () {
    setUp(() =>
        payments.opened = ApiResult.success(session(PaymentFlow.simulated)));

    testWidgets('is recorded by the server', (tester) async {
      expect((await pay(tester)).receipt, paid);
      expect(payments.calls.last, 'verify s1 true 120.0 lyd');
      expect(kept.paidAttempt(key), 31);
    });

    testWidgets('that failed tells the attempt', (tester) async {
      pages.left = false;
      payments.verified = ApiResult.success(failed);
      expect((await pay(tester)).receipt, failed);
      expect(payments.calls.last, 'verify s1 false 120.0 lyd');
      expect(kept.paidAttempt(key), isNull);
    });

    testWidgets('that was left is not recorded', (tester) async {
      pages.left = null;
      expect((await pay(tester)).receipt, isNull);
      expect(payments.calls, isNot(contains(startsWith('verify'))));
    });
  });

  group('the method', () {
    setUp(() => payments.offered = const [sadad]);

    testWidgets('is chosen first when there are several', (tester) async {
      await pay(tester);
      expect(pages.shown, ['methods sadad', 'redirect']);
      expect(payments.calls, contains('open 120.0 lyd Hotel r1 sadad'));
    });

    testWidgets('not chosen, nothing is opened', (tester) async {
      pages.chosen = null;
      expect((await pay(tester)).receipt, isNull);
      expect(payments.calls, ['methods']);
    });
  });

  group('an earlier payment', () {
    testWidgets('whose booking failed is used again', (tester) async {
      kept.paid(key, 31);
      final result = await pay(tester);
      expect(result.isReused, isTrue);
      expect(result.receipt?.attemptId, 31);
      expect(result.receipt?.paid, isTrue);
      expect(payments.calls, isEmpty);
    });

    testWidgets('that turns out paid is used', (tester) async {
      kept.opened(key, 's0');
      final result = await pay(tester);
      expect(result.isReused, isTrue);
      expect(payments.calls, ['status s0']);
    });

    testWidgets('that nobody knows about stops a second charge',
        (tester) async {
      kept.opened(key, 's0');
      payments.statuses = [null];
      expect((await pay(tester)).receipt, isNull);
      expect(kept.outcomeUnknown, isTrue);
      expect(kept.openSession(key), 's0');
      expect(payments.calls.toSet(), {'status s0'});
    });

    testWidgets('that was not made gives way to a new one', (tester) async {
      kept.opened(key, 's0');
      payments.statuses = [failed, paid];
      expect((await pay(tester)).receipt, paid);
      expect(pages.shown, ['redirect']);
    });

    testWidgets('belongs to its trip request', (tester) async {
      kept.paid(key, 31);
      final result = await pay(tester, purchase: (
        amount: 120,
        currencyCode: 'lyd',
        description: 'Hotel',
        reference: 'r1',
        tripRequestId: 9,
      ));
      expect(result.isReused, isFalse);
      expect(payments.calls, contains('open 120.0 lyd Hotel r1 request 9'));
    });
  });

  testWidgets('tells why a payment cannot be started', (tester) async {
    payments.opened = ApiResult.failure('The gateway is closed');
    final result = await pay(tester);
    expect(result.error, 'The gateway is closed');
    expect(result.receipt, isNull);
    expect(pages.shown, isEmpty);
  });

  testWidgets('each attempt starts without the doubt of the last one',
      (tester) async {
    kept.outcomeUnknown = true;
    payments.opened = ApiResult.failure('closed');
    await pay(tester);
    expect(kept.outcomeUnknown, isFalse);
  });
}
