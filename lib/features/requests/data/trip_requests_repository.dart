import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/customer_request.dart';

/// Trips customers ask for and the administrator decides on.
class TripRequestsRepository {
  const TripRequestsRepository();

  ApiService get _api => ApiService.instance;

  /// The phone number of the signed-in customer.
  String? get customerPhone => _api.currentUser?.phone;

  Future<ApiResult<List<TripRequest>>> mine() => _api.getTripRequests();

  Future<ApiResult<void>> send({
    required String offerId,
    required DateTime startDate,
    required int travelers,
    required String phone,
    required String note,
  }) =>
      _api.requestTrip(
        offerId: offerId,
        startDate: startDate,
        travelers: travelers,
        phone: phone,
        note: note,
      );

  /// Settles an approved request with a payment, or asks whether an earlier
  /// one went through: false means that it still has to be paid.
  Future<ApiResult<bool>> settle(int id, {int? attemptId}) =>
      _api.payTripRequest(id, attemptId: attemptId);

  /// Admin only.
  Future<ApiResult<List<TripRequest>>> forAdmin() =>
      _api.getAdminTripRequests();

  /// Admin only.
  Future<ApiResult<void>> review(int id,
          {required bool approve, String? note}) =>
      _api.reviewTripRequest(id, approve: approve, note: note);
}
