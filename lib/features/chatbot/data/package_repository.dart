import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../core/booking/booking_changes.dart';
import '../../../core/booking/paid_request.dart';
import '../../../core/services/api_result.dart';
import '../../../models/package_booking.dart';
import '../../../models/travel_package_proposal.dart';
import '../../../models/user_model.dart';
import '../../payment/data/payments_repository.dart';

/// The packages of Scoutly AI on the server.
class PackageRepository {
  const PackageRepository();

  /// Null when nobody is signed in.
  UserModel? get user => Session.instance.user;

  /// False while the server only simulates payments; null until it said so.
  ValueListenable<bool?> get livePayments => PaymentsRepository.live;

  /// Asks the server whether payments are real; see [livePayments].
  void readPaymentMode() => unawaited(const PaymentsRepository().methods());

  /// The prices of today, without booking or charging anything.
  Future<ApiResult<PackageOutcome>> quote(TravelPackageProposal proposal) =>
      ApiClient.instance.request((http) =>
          _post(http, '/packages/quote', {'package': proposal.toJson()}));

  /// Books every service of a paid package.
  Future<ApiResult<PackageOutcome>> confirm(PackageBookingDraft draft) async {
    final result = await paidRequest(draft.attemptId,
        (http) => _post(http, '/packages/confirm', draft.toJson()),
        settles: (outcome) => outcome.ok);
    if (result.data?.ok == true) BookingChanges.instance.report();
    return result;
  }

  static Future<PackageOutcome> _post(
      Dio http, String path, Map<String, dynamic> data) async {
    final answer = await http.post(
      path,
      data: data,
      // 409 carries the new prices or the service that is not free any more.
      options: Options(
        validateStatus: (status) =>
            status != null && (status < 300 || status == 409),
      ),
    );
    final body = answer.data;
    return PackageOutcome(answer.statusCode ?? 0,
        body is Map ? Map<String, dynamic>.from(body) : {});
  }
}
