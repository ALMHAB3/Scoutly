import 'package:dio/dio.dart';

import '../api/api_client.dart';
import '../api/api_errors.dart';
import '../services/api_result.dart';
import '../services/kept_payments.dart';

/// A request that spends the payment [attemptId], if there is one.
///
/// A payment is kept until something is booked with it (see [KeptPayments]).
/// It is used up when the request [settles] it, and also when the server
/// refuses it for good, because it must not be offered again then.
Future<ApiResult<T>> paidRequest<T>(
  int? attemptId,
  Future<T> Function(Dio http) send, {
  bool Function(T answer)? settles,
}) =>
    ApiClient.instance.request((http) async {
      try {
        final answer = await send(http);
        if (settles?.call(answer) ?? true) {
          KeptPayments.instance.used(attemptId);
        }
        return answer;
      } on DioException catch (error) {
        final reason = serverReason(error.response?.data) ?? '';
        if (reason == 'Payment attempt is already linked' ||
            reason.startsWith('PAYMENT_ATTEMPT_')) {
          KeptPayments.instance.used(attemptId);
        }
        rethrow;
      }
    });
