import '../../../core/services/api_result.dart';
import '../../../core/services/kept_payments.dart';
import '../../../models/payment_attempt_receipt.dart';
import '../../../models/payment_method_option.dart';
import '../../../models/payment_session.dart';
import '../data/payments_repository.dart';

/// What is being paid for. A [tripRequestId] names the request it settles.
typedef Purchase = ({
  double amount,
  String currencyCode,
  String description,
  String reference,
  int? tripRequestId,
});

/// The pages of a payment, opened by the view.
typedef PaymentPages = ({
  /// False once the customer has left the page they pay from.
  bool Function() areOpen,

  /// Whether this device can pay inside the app.
  bool takesNative,

  /// Null when the customer goes back.
  Future<PaymentMethodOption?> Function(
      List<PaymentMethodOption> methods) chooseMethod,

  /// True when the customer finished paying, false when that failed, and
  /// null when they left. Only the server knows whether they paid.
  Future<bool?> Function(PaymentSession session) pay,
});

/// What came of a payment. The receipt is null when nothing was paid;
/// [KeptPayments.outcomeUnknown] tells when that is not certain.
typedef PaymentResult = ({
  PaymentAttemptReceipt? receipt,

  /// An earlier payment is used, and nothing was charged now.
  bool isReused,

  /// What the server says when the payment cannot be started.
  String? error,
});

/// The steps of a payment: an earlier one that is still unused, the method,
/// the page of the gateway, and the word of the server.
///
/// A payment that did not become a booking is used again for the same
/// purchase, see [KeptPayments].
class PaymentDesk {
  PaymentDesk({PaymentsRepository payments = const PaymentsRepository()})
      : _payments = payments;

  final PaymentsRepository _payments;
  final _kept = KeptPayments.instance;

  static const _pause = Duration(seconds: 2);
  static const PaymentResult _nothing =
      (receipt: null, isReused: false, error: null);

  Future<PaymentResult> pay(Purchase purchase, PaymentPages pages) async {
    _kept.outcomeUnknown = false;
    final request = purchase.tripRequestId;
    final key = KeptPayments.keyFor(
      account: _payments.account,
      description: request == null
          ? purchase.description
          : '${purchase.description}|$request',
      amount: purchase.amount,
      currency: purchase.currencyCode,
    );

    if (!await _settleEarlier(key, pages)) return _nothing;
    if (_kept.paidAttempt(key) case final attempt?) {
      return (
        receipt: PaymentAttemptReceipt(
            attemptId: attempt, paid: true, status: 'success'),
        isReused: true,
        error: null,
      );
    }

    // Without methods the page of the gateway opens directly.
    final methods = await _payments.methods();
    if (!pages.areOpen()) return _nothing;
    PaymentMethodOption? method;
    if (methods.isNotEmpty) {
      method = await pages.chooseMethod(methods);
      if (method == null || !pages.areOpen()) return _nothing;
    }

    final opened = await _payments.open(
      tripRequestId: request,
      amount: purchase.amount,
      currencyCode: purchase.currencyCode,
      description: purchase.description,
      reference: purchase.reference,
      method: method?.id,
      isNative: pages.takesNative,
    );
    if (!pages.areOpen()) return _nothing;
    final session = opened.data;
    if (session == null) {
      return (receipt: null, isReused: false, error: opened.errorMessage);
    }
    final receipt = session.flow == PaymentFlow.simulated
        ? await _paySimulated(key, session, purchase, pages)
        : await _payReally(key, session, pages);
    return (receipt: receipt, isReused: false, error: null);
  }

  /// Finds out what came of a payment page that was opened before. False
  /// when that is not known, so nothing may be charged now.
  Future<bool> _settleEarlier(String key, PaymentPages pages) async {
    final session = _kept.openSession(key);
    if (session == null || _kept.paidAttempt(key) != null) return true;
    final receipt = (await _statusOf(session)).data;
    if (!pages.areOpen()) return false;
    if (receipt == null || receipt.pending && _kept.isConfirming(key)) {
      _kept.outcomeUnknown = true;
      return false;
    }
    if (receipt.paid && receipt.attemptId != null) {
      _kept.paid(key, receipt.attemptId!);
    } else {
      _kept.closed(key);
    }
    return true;
  }

  /// Inside the app or on the page of the gateway.
  Future<PaymentAttemptReceipt?> _payReally(
      String key, PaymentSession session, PaymentPages pages) async {
    _kept.opened(key, session.sessionId);
    final isFinished = await pages.pay(session);
    if (!pages.areOpen()) return null;

    var status = await _statusOf(session.sessionId);
    if (session.flow == PaymentFlow.native && isFinished == true) {
      // MyPay may record the payment a moment after the app shows it.
      for (var i = 0; i < 4 && status.data?.pending == true; i++) {
        await Future<void>.delayed(_pause);
        status = await _statusOf(session.sessionId);
      }
      if (status.data?.pending != false && status.data?.paid != true) {
        _kept
          ..confirming(key)
          ..outcomeUnknown = true;
        return null;
      }
      if (!pages.areOpen()) return null;
    }

    final receipt = status.data;
    if (receipt == null) {
      // Not "unpaid": the session stays open for the next attempt.
      _kept.outcomeUnknown = true;
      return null;
    }
    if (receipt.paid && receipt.attemptId != null) {
      _kept.paid(key, receipt.attemptId!);
    } else if (!receipt.pending) {
      _kept.closed(key);
    }
    return receipt.paid ? receipt : null;
  }

  Future<PaymentAttemptReceipt?> _paySimulated(String key,
      PaymentSession session, Purchase purchase, PaymentPages pages) async {
    final isPaid = await pages.pay(session);
    if (isPaid == null || !pages.areOpen()) return null;
    final receipt = (await _payments.verify(
      session.sessionId,
      paid: isPaid,
      amount: purchase.amount,
      currencyCode: purchase.currencyCode,
    ))
        .data;
    if (receipt != null && receipt.paid && receipt.attemptId != null) {
      _kept.paid(key, receipt.attemptId!);
    }
    return receipt;
  }

  /// The word of the server, asked for again after a moment when the network
  /// drops right after the payment.
  Future<ApiResult<PaymentAttemptReceipt>> _statusOf(String sessionId) async {
    var status = await _payments.status(sessionId);
    for (var i = 0; i < 2 && status.isFailure; i++) {
      await Future<void>.delayed(_pause);
      status = await _payments.status(sessionId);
    }
    return status;
  }
}
