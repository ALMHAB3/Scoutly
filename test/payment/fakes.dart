import 'dart:async';

import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/payment/data/payments_repository.dart';
import 'package:scoutly/features/payment/view_models/payment_desk.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:scoutly/models/payment_method_option.dart';
import 'package:scoutly/models/payment_session.dart';

const sadad =
    PaymentMethodOption(id: 'sadad', group: PaymentMethodGroup.wallets);

PaymentSession session(PaymentFlow flow, {double? amount, String? currency}) =>
    PaymentSession(
      sessionId: 's1',
      checkoutUrl: 'https://pay.example.com/s1',
      flow: flow,
      amount: amount,
      currencyCode: currency,
    );

const paid =
    PaymentAttemptReceipt(attemptId: 31, paid: true, status: 'success');
const failed =
    PaymentAttemptReceipt(attemptId: 31, paid: false, status: 'failed');
const pending =
    PaymentAttemptReceipt(attemptId: null, paid: false, status: 'pending');

class FakePaymentsRepository implements PaymentsRepository {
  final calls = <String>[];

  @override
  String? account = 'aya@example.com';

  List<PaymentMethodOption> offered = const [];
  ApiResult<PaymentSession> opened =
      ApiResult.success(session(PaymentFlow.redirect));

  /// What the server says each time it is asked; the last one repeats, and
  /// null means no answer.
  List<PaymentAttemptReceipt?> statuses = [paid];
  ApiResult<PaymentAttemptReceipt> verified = ApiResult.success(paid);

  @override
  Future<List<PaymentMethodOption>> methods() async {
    calls.add('methods');
    return offered;
  }

  @override
  Future<ApiResult<PaymentSession>> open({
    int? tripRequestId,
    required double amount,
    required String currencyCode,
    required String description,
    required String reference,
    String? method,
    bool isNative = false,
  }) async {
    calls.add([
      'open $amount $currencyCode $description $reference',
      if (tripRequestId != null) 'request $tripRequestId',
      if (method != null) method,
      if (isNative) 'native',
    ].join(' '));
    return opened;
  }

  @override
  Future<ApiResult<PaymentAttemptReceipt>> status(String sessionId) async {
    calls.add('status $sessionId');
    final receipt = statuses.length > 1 ? statuses.removeAt(0) : statuses.first;
    return receipt == null
        ? ApiResult.failure('no answer')
        : ApiResult.success(receipt);
  }

  @override
  Future<ApiResult<PaymentAttemptReceipt>> verify(
    String sessionId, {
    required bool paid,
    required double amount,
    required String currencyCode,
  }) async {
    calls.add('verify $sessionId $paid $amount $currencyCode');
    return verified;
  }
}

/// The pages of a payment, answered as the test says.
class FakePages {
  var areOpen = true;
  var takesNative = false;
  PaymentMethodOption? chosen = sadad;

  /// How the customer leaves the page of the payment.
  bool? left = true;

  /// Runs while the page of the payment is open.
  void Function() onPay = () {};
  final shown = <String>[];

  PaymentPages get pages => (
        areOpen: () => areOpen,
        takesNative: takesNative,
        chooseMethod: (methods) async {
          shown.add('methods ${methods.map((method) => method.id).join(',')}');
          return chosen;
        },
        pay: (session) async {
          shown.add(session.flow.name);
          onPay();
          return left;
        },
      );
}
