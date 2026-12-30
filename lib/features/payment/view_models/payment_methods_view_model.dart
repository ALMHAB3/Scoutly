import '../../../core/mvvm/view_model.dart';
import '../../../models/payment_method_option.dart';
import '../data/payments_repository.dart';

/// The payment methods shown on a booking page.
class PaymentMethodsViewModel extends ViewModel {
  PaymentMethodsViewModel(
      {PaymentsRepository payments = const PaymentsRepository()})
      : _payments = payments;

  final PaymentsRepository _payments;

  /// Empty until they are read, and when the gateway offers none.
  List<PaymentMethodOption> get methods => _methods;
  List<PaymentMethodOption> _methods = const [];

  Future<void> load() async {
    _methods = await _payments.methods();
    notifyListeners();
  }
}
