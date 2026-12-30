import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../data/payments_repository.dart';

/// Waits for the server to know what came of a payment that the customer
/// makes in another browser tab.
class PaymentWaitViewModel extends ViewModel {
  PaymentWaitViewModel(
    this._sessionId, {
    PaymentsRepository payments = const PaymentsRepository(),
    Duration askEvery = const Duration(seconds: 3),
  }) : _payments = payments {
    _timer = Timer.periodic(askEvery, (_) => check());
  }

  final String _sessionId;
  final PaymentsRepository _payments;
  late final Timer _timer;
  bool _isAsking = false;

  /// Null while the outcome is not known.
  bool? get isPaid => _isPaid;
  bool? _isPaid;

  /// Asks the server now. True when it does not know the outcome yet; false
  /// also when it is being asked already.
  Future<bool> check() async {
    if (_isAsking || _isPaid != null) return false;
    _isAsking = true;
    final receipt = (await _payments.status(_sessionId)).data;
    _isAsking = false;
    if (isDisposed) return false;
    if (receipt == null || receipt.pending) return true;
    _isPaid = receipt.paid;
    _timer.cancel();
    notifyListeners();
    return false;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}
