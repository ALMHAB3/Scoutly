import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../core/services/api_result.dart';
import '../../../global_widgets/locale_controller.dart';
import '../../../models/payment_attempt_receipt.dart';
import '../../../models/payment_method_option.dart';
import '../../../models/payment_session.dart';

/// Payments. Only the server talks to the payment gateway; the app opens the
/// page of the gateway and asks the server how it ended.
class PaymentsRepository {
  const PaymentsRepository();

  static ApiClient get _api => ApiClient.instance;

  /// False while the server only simulates payments; null until it said so.
  static final live = ValueNotifier<bool?>(null);

  /// The account that pays; null for a guest.
  String? get account => Session.instance.user?.email;

  /// How the gateway can be paid; none without a connection.
  Future<List<PaymentMethodOption>> methods() async {
    try {
      final answer = (await _api.http.get('/payments/methods')).data as Map;
      live.value = answer['live'] == true;
      if (answer['methods'] == null) return const [];
      return rowsOf(answer, 'methods')
          .map(PaymentMethodOption.fromJson)
          .whereType<PaymentMethodOption>()
          .toList();
    } catch (error) {
      debugPrint('Payment methods unavailable: $error');
      return const [];
    }
  }

  /// Starts a payment. With [tripRequestId] it settles that request;
  /// [isNative] asks for the checkout inside the app instead of a page.
  Future<ApiResult<PaymentSession>> open({
    int? tripRequestId,
    required double amount,
    required String currencyCode,
    required String description,
    required String reference,
    String? method,
    bool isNative = false,
  }) =>
      _api.request((http) async {
        final answer = await http.post('/payments/checkout', data: {
          if (tripRequestId != null) 'trip_request_id': tripRequestId,
          'amount': amount,
          'currency': currencyCode.toUpperCase(),
          'description': description,
          'reference_id': reference,
          if (method != null) 'payment_method': method,
          if (isNative) 'native': true,
          'lang': LocaleController.instance.locale.languageCode,
        });
        return PaymentSession.fromJson(answer.data as Map<String, dynamic>);
      });

  /// Whether the customer paid, or still has the page of the gateway open.
  Future<ApiResult<PaymentAttemptReceipt>> status(String sessionId) =>
      _api.request((http) async {
        final answer = (await http.get(_verify(sessionId))).data as Map;
        return answer['attempted'] == true
            ? PaymentAttemptReceipt.fromJson(Map<String, dynamic>.from(answer))
            : const PaymentAttemptReceipt(
                attemptId: null, paid: false, status: 'pending');
      });

  /// Records how the simulated page ended. The server decides what counts,
  /// not what the page showed.
  Future<ApiResult<PaymentAttemptReceipt>> verify(
    String sessionId, {
    required bool paid,
    required double amount,
    required String currencyCode,
  }) =>
      _api.request((http) async {
        final answer = await http.post(_verify(sessionId), data: {
          'paid': paid,
          'amount': amount,
          'currency': currencyCode.toUpperCase(),
        });
        return PaymentAttemptReceipt.fromJson(
            Map<String, dynamic>.from(answer.data as Map));
      });

  static String _verify(String sessionId) =>
      '/payments/verify/${Uri.encodeComponent(sessionId)}';
}
