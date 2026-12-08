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

  static String _stringFromDynamic(dynamic value, [String fallback = '']) {
    if (value == null) return fallback;
    if (value is String) return value;
    return value.toString();
  }

  factory PaymentSession.fromJson(Map<String, dynamic> json) {
    final checkoutUrl = _stringFromDynamic(json['checkout_url']);
    final flow = switch (json['flow']) {
      'redirect' => PaymentFlow.redirect,
      'simulated' => PaymentFlow.simulated,
      _ => checkoutUrl.startsWith('mock://')
          ? PaymentFlow.simulated
          : PaymentFlow.redirect,
    };
    final amount = json['amount'];
    final currency = _stringFromDynamic(json['currency']).trim();
    return PaymentSession(
      sessionId: _stringFromDynamic(json['session_id']),
      checkoutUrl: checkoutUrl,
      flow: flow,
      amount: amount is num ? amount.toDouble() : double.tryParse('$amount'),
      currencyCode: currency.isEmpty ? null : currency.toUpperCase(),
    );
  }
}
