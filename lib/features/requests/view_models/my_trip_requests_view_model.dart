import 'dart:async';

import '../../../core/booking/charge.dart';
import '../../../core/mvvm/list_view_model.dart';
import '../../../models/customer_request.dart';
import '../../../models/payment_attempt_receipt.dart';
import '../data/trip_requests_repository.dart';

enum PayOutcome {
  paid,

  /// The customer left the checkout or the payment was refused.
  unpaid,

  /// The server did not answer or did not accept the payment.
  failed,
}

/// `attemptId` names a payment that was made although the request could not
/// be settled with it.
typedef PayResult = ({PayOutcome outcome, String? error, int? attemptId});

/// Opens the checkout, which has screens of its own, for `amount` in
/// `currency`.
typedef TripCheckout = Future<PaymentAttemptReceipt?> Function(
    double amount, String currency);

/// The trips the customer asked for, and paying for the approved ones.
class MyTripRequestsViewModel extends ListViewModel<TripRequest> {
  MyTripRequestsViewModel({
    TripRequestsRepository trips = const TripRequestsRepository(),
  })  : _trips = trips,
        super(trips.mine);

  final TripRequestsRepository _trips;
  final _paying = <int>{};

  bool isPaying(int id) => _paying.contains(id);

  /// Null when the request is being paid already.
  Future<PayResult?> pay(
    TripRequest request, {
    required TripCheckout checkout,
  }) async {
    if (!_paying.add(request.id)) return null;
    notifyListeners();
    var paid = false;
    try {
      final result = await _pay(request, checkout);
      paid = result.outcome == PayOutcome.paid;
      return result;
    } finally {
      // A paid request keeps its button busy until the list shows it as paid.
      if (paid) {
        unawaited(reload().whenComplete(() => _finished(request.id)));
      } else {
        _finished(request.id);
      }
    }
  }

  Future<PayResult> _pay(TripRequest request, TripCheckout checkout) async {
    // An earlier payment may have gone through without the app knowing.
    var settled = await _trips.settle(request.id);
    int? attemptId;
    if (settled.data == false) {
      final charge = customerCharge(request.total);
      final receipt = await checkout(charge.amount, charge.currency);
      if (receipt == null || !receipt.paid) {
        return (outcome: PayOutcome.unpaid, error: null, attemptId: null);
      }
      attemptId = receipt.attemptId;
      settled = await _trips.settle(request.id, attemptId: attemptId);
    }
    return (
      outcome: settled.data == true ? PayOutcome.paid : PayOutcome.failed,
      error: settled.errorMessage,
      attemptId: attemptId,
    );
  }

  void _finished(int id) {
    _paying.remove(id);
    notifyListeners();
  }
}
