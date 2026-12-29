import '../../../core/mvvm/list_view_model.dart';
import '../../../models/customer_request.dart';
import '../data/passport_requests_repository.dart';

/// The customer's passports and whether another one can be sent.
class PassportViewModel extends ListViewModel<PassportRequest> {
  PassportViewModel({
    PassportRequestsRepository passports = const PassportRequestsRepository(),
  }) : super(passports.mine);

  PassportRequest? get latest => items?.firstOrNull;

  /// Only when the list is known and none is waiting for a decision.
  bool get canSend =>
      items != null && error == null && latest?.isPending != true;
}
