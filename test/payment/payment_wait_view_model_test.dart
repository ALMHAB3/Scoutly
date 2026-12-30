import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/payment/view_models/payment_wait_view_model.dart';

import 'fakes.dart';

void main() {
  late FakePaymentsRepository payments;
  late PaymentWaitViewModel wait;

  setUp(() => payments = FakePaymentsRepository()..statuses = [pending]);

  void waiting(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        wait = PaymentWaitViewModel('s1', payments: payments);
        try {
          await body(tester);
        } finally {
          wait.dispose();
        }
      });

  waiting('asks the server until it knows the outcome', (tester) async {
    await tester.pump(const Duration(seconds: 3));
    expect(wait.isPaid, isNull);
    payments.statuses = [paid];
    await tester.pump(const Duration(seconds: 3));
    expect(wait.isPaid, isTrue);
    await tester.pump(const Duration(seconds: 9));
    expect(payments.calls, hasLength(2));
  });

  waiting('a payment that failed ends the wait too', (tester) async {
    payments.statuses = [failed];
    await tester.pump(const Duration(seconds: 3));
    expect(wait.isPaid, isFalse);
  });

  waiting('tells when the outcome is still open', (tester) async {
    expect(await wait.check(), isTrue);
    payments.statuses = [null];
    expect(await wait.check(), isTrue);
    payments.statuses = [paid];
    expect(await wait.check(), isFalse);
  });

  waiting('asks once at a time', (tester) async {
    final first = wait.check();
    expect(await wait.check(), isFalse);
    await first;
    expect(payments.calls, hasLength(1));
  });

  testWidgets('asks no more after the page is closed', (tester) async {
    PaymentWaitViewModel('s1', payments: payments).dispose();
    await tester.pump(const Duration(seconds: 9));
    expect(payments.calls, isEmpty);
  });
}
