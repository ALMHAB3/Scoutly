import 'dart:async';
import 'dart:typed_data';

import '../../../core/mvvm/list_view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/customer_request.dart';
import '../data/passport_requests_repository.dart';
import '../data/trip_requests_repository.dart';

/// Requests the administrator approves or rejects.
abstract class ReviewViewModel<T extends CustomerRequest>
    extends ListViewModel<T> {
  ReviewViewModel(super.load, this._decide);

  final Future<ApiResult<void>> Function(int id,
      {required bool approve, String? note}) _decide;
  final _reviewing = <int>{};

  bool isReviewing(int id) => _reviewing.contains(id);

  Future<ApiResult<void>> review(int id,
      {required bool approve, String? note}) async {
    _reviewing.add(id);
    notifyListeners();
    final result = await _decide(id, approve: approve, note: note);
    _reviewing.remove(id);
    notifyListeners();
    // Also after a failure: someone else may have decided already.
    unawaited(reload());
    return result;
  }
}

class AdminTripRequestsViewModel extends ReviewViewModel<TripRequest> {
  AdminTripRequestsViewModel({
    TripRequestsRepository trips = const TripRequestsRepository(),
  }) : super(trips.forAdmin, trips.review);
}

class AdminPassportRequestsViewModel extends ReviewViewModel<PassportRequest> {
  AdminPassportRequestsViewModel({
    PassportRequestsRepository passports = const PassportRequestsRepository(),
  })  : _passports = passports,
        super(passports.forAdmin, passports.review);

  final PassportRequestsRepository _passports;

  Future<ApiResult<Uint8List>> photo(int id) => _passports.photo(id);
}
