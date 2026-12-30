import '../../../core/mvvm/view_model.dart';
import '../../../core/utils/validators.dart';
import '../data/auth_repository.dart';

/// Asks for a code that allows choosing a new password.
class ForgotPasswordViewModel extends ViewModel {
  ForgotPasswordViewModel({AuthRepository auth = const AuthRepository()})
      : _auth = auth;

  final AuthRepository _auth;

  bool get isBusy => _busy;
  bool _busy = false;

  bool get isEmailInvalid => _emailInvalid;
  bool _emailInvalid = false;

  /// Why no code was sent.
  String? get error => _error;
  String? _error;

  /// The customer is changing the email.
  void corrected() {
    _emailInvalid = false;
    _error = null;
    notifyListeners();
  }

  /// [enterCode] opens the page that takes the code; until it closes, nothing
  /// more is sent.
  Future<void> send(
    String email, {
    required Future<void> Function(String email) enterCode,
  }) async {
    if (_busy) return;
    _emailInvalid = !Validators.isEmail(email);
    _error = null;
    _busy = !_emailInvalid;
    notifyListeners();
    if (_emailInvalid) return;
    final address = email.trim();
    final result = await _auth.sendResetCode(address);
    _error = result.errorMessage;
    if (result.isSuccess) await enterCode(address);
    _busy = false;
    notifyListeners();
  }
}
