import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/package_booking.dart';
import '../../../models/travel_package_proposal.dart';
import '../../../models/user_model.dart';

/// The packages of Scoutly AI on the server.
class PackageRepository {
  const PackageRepository();

  static ApiService get _api => ApiService.instance;

  /// Null when nobody is signed in.
  UserModel? get user => _api.currentUser;

  /// False while the server only simulates payments; null until it said so.
  ValueListenable<bool?> get livePayments => _api.livePayments;

  /// Asks the server whether payments are real; see [livePayments].
  void readPaymentMode() => unawaited(_api.getPaymentMethods());

  /// The prices of today, without booking or charging anything.
  Future<ApiResult<PackageOutcome>> quote(TravelPackageProposal proposal) =>
      _api.quotePackage(proposal);

  /// Books every service of a paid package.
  Future<ApiResult<PackageOutcome>> confirm(PackageBookingDraft draft) =>
      _api.confirmPackage(draft.toJson());
}
