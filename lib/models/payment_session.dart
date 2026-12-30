import '../core/utils/json_values.dart';

/// How the customer completes a payment session.
enum PaymentFlow {
  /// The payment simulator (no real gateway configured on the server).
  simulated,

  /// The gateway's hosted payment page (MyPay).
  redirect,

  /// MyPay's checkout inside the app (Android and iOS).
  native,
}

/// What MyPay's package needs to take one payment. No merchant keys.
class NativePayment {
  final String sessionId;
  final String sessionToken;
  final bool sandbox;

  /// MyPay's name of the method the customer chose.
  final String gateway;

  const NativePayment({
    required this.sessionId,
    required this.sessionToken,
    required this.sandbox,
    required this.gateway,
  });

  /// Null when anything is missing.
  static NativePayment? fromJson(Object? json) {
    if (json is! Map) return null;
    final sessionId = stringFromDynamic(json['session_id']);
    final sessionToken = stringFromDynamic(json['session_token']);
    final environment = json['environment'];
    final gateway = stringFromDynamic(json['gateway']);
    if (sessionId.isEmpty ||
        sessionToken.isEmpty ||
        gateway.isEmpty ||
        (environment != 'sandbox' && environment != 'production')) {
      return null;
    }
    return NativePayment(
      sessionId: sessionId,
      sessionToken: sessionToken,
      sandbox: environment == 'sandbox',
      gateway: gateway,
    );
  }
}

class PaymentSession {
  final String sessionId;
  final String checkoutUrl;
  final PaymentFlow flow;

  /// Set exactly when [flow] is [PaymentFlow.native].
  final NativePayment? native;

  /// What the gateway charges (real payments are charged in LYD).
  final double? amount;
  final String? currencyCode;

  const PaymentSession({
    required this.sessionId,
    required this.checkoutUrl,
    this.flow = PaymentFlow.simulated,
    this.amount,
    this.currencyCode,
    this.native,
  });

  /// What the gateway's page says when it leaves for [url]: paid, not paid,
  /// or null for any other address. The server sends the page there.
  static bool? outcomeOf(String url) {
    if (url.contains('/payments/success')) return true;
    if (url.contains('/payments/cancel')) return false;
    return null;
  }

  factory PaymentSession.fromJson(Map<String, dynamic> json) {
    final checkoutUrl = stringFromDynamic(json['checkout_url']);
    final native = json['flow'] == 'native'
        ? NativePayment.fromJson(json['native'])
        : null;
    final flow = switch (json['flow']) {
      'native' when native != null => PaymentFlow.native,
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
      native: native,
      amount: amount is num ? amount.toDouble() : double.tryParse('$amount'),
      currencyCode: currency.isEmpty ? null : currency.toUpperCase(),
    );
  }
}
