import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../core/utils/validators.dart';
import '../data/auth_repository.dart';

enum ResetStep { code, password, done }

/// [refused] comes with the server's reason in [VerifyCodeViewModel.error].
enum ResetProblem { incompleteCode, shortPassword, differentPasswords, refused }

/// Takes the code that was sent to [email], then the new password.
class VerifyCodeViewModel extends ViewModel {
  VerifyCodeViewModel(this.email,
      {AuthRepository auth = const AuthRepository()})
      : _auth = auth {
    // A code was sent just before this screen opened.
    _waitToResend();
  }

  static const codeLength = 6;

  /// The server ignores a new request within a minute of the last one.
  static const _resendSeconds = 60;

  final String email;
  final AuthRepository _auth;
  Timer? _timer;
  String _code = '';

  ResetStep get step => _step;
  ResetStep _step = ResetStep.code;

  ResetProblem? get problem => _problem;
  ResetProblem? _problem;

  String? get error => _error;
  String? _error;

  bool get isBusy => _busy;
  bool _busy = false;

  /// Zero when a new code can be requested.
  int get secondsToResend => _secondsToResend;
  int _secondsToResend = 0;

  bool get isDemo => _auth.isDemoReset;

  /// The customer is changing what was wrong.
  void corrected() {
    _problem = null;
    _error = null;
    notifyListeners();
  }

  Future<void> verify(String code) async {
    if (_busy) return;
    if (code.length != codeLength) return _stop(ResetProblem.incompleteCode);
    _code = code;
    final result =
        await _send(() => _auth.verifyResetCode(email: email, code: code));
    if (result.isSuccess) _step = ResetStep.password;
    notifyListeners();
  }

  /// True once the password was changed.
  Future<bool> changePassword(String password, String confirmation) async {
    if (_busy) return false;
    if (password.length < Validators.minPasswordLength) {
      _stop(ResetProblem.shortPassword);
      return false;
    }
    if (password != confirmation) {
      _stop(ResetProblem.differentPasswords);
      return false;
    }
    final result = await _send(() =>
        _auth.resetPassword(email: email, code: _code, newPassword: password));
    if (result.isSuccess) {
      _step = ResetStep.done;
    } else if (_auth.problemOf(result) == AuthProblem.invalidResetCode) {
      // The code ran out while the password was being chosen, so the customer
      // needs the step where a new one can be requested.
      _step = ResetStep.code;
    }
    notifyListeners();
    return result.isSuccess;
  }

  /// True once a new code is on its way.
  Future<bool> resend() async {
    if (_busy || _secondsToResend > 0) return false;
    final result = await _send(() => _auth.sendResetCode(email));
    if (result.isSuccess) _waitToResend();
    notifyListeners();
    return result.isSuccess;
  }

  void _stop(ResetProblem problem) {
    _problem = problem;
    _error = null;
    notifyListeners();
  }

  Future<ApiResult<void>> _send(
      Future<ApiResult<void>> Function() request) async {
    _problem = null;
    _error = null;
    _busy = true;
    notifyListeners();
    final result = await request();
    _busy = false;
    if (result.isFailure) {
      _problem = ResetProblem.refused;
      _error = result.errorMessage;
    }
    return result;
  }

  void _waitToResend() {
    _timer?.cancel();
    if (isDisposed) return;
    _secondsToResend = _resendSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _secondsToResend--;
      if (_secondsToResend == 0) timer.cancel();
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
