import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/models/payment_method_option.dart';
import 'package:scoutly/models/payment_session.dart';

void main() {
  test('real payments open the gateway page; the simulator stays simulated',
      () {
    final mypay = PaymentSession.fromJson({
      'session_id': 'mp_x',
      'flow': 'redirect',
      'checkout_url': 'https://mypay.ly/pay/v1/user/payment/preview/ABC',
      'amount': 160.01,
      'currency': 'lyd',
    });
    expect(mypay.flow, PaymentFlow.redirect);
    expect(mypay.amount, 160.01);
    expect(mypay.currencyCode, 'LYD');
    expect(
        PaymentSession.fromJson(
            {'session_id': 'mock_1', 'checkout_url': 'mock://checkout'}).flow,
        PaymentFlow.simulated);

    final sadad = PaymentMethodOption.fromJson(
        {'id': 'sadad', 'group': 'wallets', 'flow': 'redirect'})!;
    expect(sadad.flow, 'redirect');
    // An old in-app code flow is not a flow the app knows any more.
    expect(
        PaymentMethodOption.fromJson({'id': 'sadad', 'flow': 'otp'})!.flow,
        isNull);
  });
}
