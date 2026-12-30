import '../../../core/services/api_result.dart';
import '../../../core/utils/validators.dart';
import '../data/auth_repository.dart';
import 'email_code_view_model.dart';

enum ResetStep { code, password, done }

enum PasswordProblem { tooShort, different }

/// Takes the code that was sent to [email], then the new password.
class VerifyCodeViewModel extends EmailCodeViewModel {
  VerifyCodeViewModel(String email,
      {AuthRepository auth = const AuthRepository()})
      : super(email, auth);

  String _code = '';

  ResetStep get step => _step;
  ResetStep _step = ResetStep.code;

  /// What is wrong with the new password; it was not sent.
  PasswordProblem? get passwordProblem => _passwordProblem;
  PasswordProblem? _passwordProblem;

  @override
  void corrected() {
    _passwordProblem = null;
    super.corrected();
  }

  Future<void> verify(String code) async {
    final result = await submit(
        code, () => auth.verifyResetCode(email: email, code: code));
    if (result == null || result.isFailure) return;
    _code = code;
    _step = ResetStep.password;
    notifyListeners();
  }

  /// True once the password was changed.
  Future<bool> changePassword(String password, String confirmation) async {
    if (isBusy) return false;
    if (password.length < Validators.minPasswordLength) {
      return _refuse(PasswordProblem.tooShort);
    }
    if (password != confirmation) return _refuse(PasswordProblem.different);
    final result = await send(() =>
        auth.resetPassword(email: email, code: _code, newPassword: password));
    if (result == null) return false;
    if (result.isSuccess) {
      _step = ResetStep.done;
    } else if (auth.problemOf(result) == AuthProblem.invalidCode) {
      // The code ran out while the password was being chosen, so the customer
      // needs the step where a new one can be requested.
      _step = ResetStep.code;
    }
    notifyListeners();
    return result.isSuccess;
  }

  bool _refuse(PasswordProblem problem) {
    corrected();
    _passwordProblem = problem;
    notifyListeners();
    return false;
  }

  @override
  Future<ApiResult<void>> requestCode() => auth.sendResetCode(email);
}
