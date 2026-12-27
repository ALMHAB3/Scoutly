import '../core/utils/json_values.dart';

/// How the customer completes a payment session.
enum PaymentFlow {
  /// The payment simulator (no real gateway configured on the server).
  simulated,

  /// The gateway's hosted payment page (MyPay).
  redirect,
}

class PaymentSession {
  final String sessionId;
  final String checkoutUrl;
  final PaymentFlow flow;

  /// What the gateway charges (real payments are charged in LYD).
  final double? amount;
  final String? currencyCode;

  const PaymentSession({
    required this.sessionId,
    required this.checkoutUrl,
    this.flow = PaymentFlow.simulated,
    this.amount,
    this.currencyCode,
  });

  factory PaymentSession.fromJson(Map<String, dynamic> json) {
    final checkoutUrl = stringFromDynamic(json['checkout_url']);
    final flow = switch (json['flow']) {
      'redirect' => PaymentFlow.redirect,
      'simulated' => PaymentFlow.simulated,
      _ => checkoutUrl.startsWith('mock://')
          ? PaymentFlow.simulated
          : PaymentFlow.redirect,
    };
    final amount = json['amount'];
    final currency = stringFromDynamic(json['currency']).trim();
    return PaymentSession(
      sessionId: stringFromDynamic(json['session_id']),
      checkoutUrl: checkoutUrl,
      flow: flow,
      amount: amount is num ? amount.toDouble() : double.tryParse('$amount'),
      currencyCode: currency.isEmpty ? null : currency.toUpperCase(),
    );
  }
}
