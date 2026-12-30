import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../core/booking/paid_request.dart';
import '../../../core/services/api_result.dart';
import '../../../core/utils/iso_day.dart';
import '../../../models/customer_request.dart';
import 'send_review.dart';

/// Trips customers ask for and the administrator decides on.
class TripRequestsRepository {
  const TripRequestsRepository();

  static ApiClient get _api => ApiClient.instance;

  static const _path = '/trip-requests';
  static const _forAdmin = '/admin/trip-requests';

  /// The phone number of the signed-in customer.
  String? get customerPhone => Session.instance.user?.phone;

  Future<ApiResult<List<TripRequest>>> mine() =>
      _api.list(_path, 'requests', TripRequest.fromJson);

  /// Asks for a ready-made trip; no passport and no payment.
  Future<ApiResult<void>> send({
    required String offerId,
    required DateTime startDate,
    required int travelers,
    required String phone,
    required String note,
  }) =>
      _api.save(_path, {
        'offer_id': offerId,
        'start_date': isoDay(startDate),
        'travelers': travelers,
        'phone': phone,
        'note': note,
      });

  /// Settles an approved request with a payment, or asks whether an earlier
  /// one went through: false means that it still has to be paid.
  Future<ApiResult<bool>> settle(int id, {int? attemptId}) =>
      paidRequest(attemptId, (http) async {
        final answer = await http.post('$_path/$id/pay', data: {
          if (attemptId != null) 'payment_attempt_id': attemptId,
        });
        return (answer.data as Map)['paid'] == true;
      }, settles: (paid) => paid);

  /// Admin only.
  Future<ApiResult<List<TripRequest>>> forAdmin() =>
      _api.list(_forAdmin, 'requests', TripRequest.fromJson);

  /// Admin only.
  Future<ApiResult<void>> review(int id,
          {required bool approve, String? note}) =>
      sendReview(_forAdmin, id, approve: approve, note: note);
}
