/// How the customer completes a payment session.
enum PaymentFlow {
  /// The payment simulator (no real gateway configured on the server).
  simulated,

  /// A wallet payment confirmed with a code sent by SMS (Sadad, Edfaali).
  otp,

  /// The gateway's hosted card page.
  redirect,
}

class PaymentSession {
  final String sessionId;
  final String checkoutUrl;
  final PaymentFlow flow;

  /// Digits of the SMS code, for [PaymentFlow.otp].
  final int? otpLength;

  /// What the gateway charges (real payments are charged in LYD).
  final double? amount;
  final String? currencyCode;

  const PaymentSession({
    required this.sessionId,
    required this.checkoutUrl,
    this.flow = PaymentFlow.simulated,
    this.otpLength,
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
      'otp' => PaymentFlow.otp,
      'redirect' => PaymentFlow.redirect,
      'simulated' => PaymentFlow.simulated,
      _ => checkoutUrl.startsWith('mock://')
          ? PaymentFlow.simulated
          : PaymentFlow.redirect,
    };
    final otpLength = json['otp_length'];
    final amount = json['amount'];
    final currency = _stringFromDynamic(json['currency']).trim();
    return PaymentSession(
      sessionId: _stringFromDynamic(json['session_id']),
      checkoutUrl: checkoutUrl,
      flow: flow,
      otpLength:
          otpLength is num ? otpLength.toInt() : int.tryParse('$otpLength'),
      amount: amount is num ? amount.toDouble() : double.tryParse('$amount'),
      currencyCode: currency.isEmpty ? null : currency.toUpperCase(),
    );
  }
}
