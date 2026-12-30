import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../data/auth_repository.dart';

/// Takes the code that was mailed to [email], and has a new one sent.
abstract class EmailCodeViewModel extends ViewModel {
  EmailCodeViewModel(this.email, this.auth) {
    // A code was sent just before the page opened.
    _waitToResend();
  }

  static const codeLength = 6;

  /// The server ignores a new request within a minute of the last one.
  static const _resendSeconds = 60;

  final String email;

  @protected
  final AuthRepository auth;
  Timer? _timer;

  /// Digits were missing when the code was sent.
  bool get isCodeIncomplete => _codeIncomplete;
  bool _codeIncomplete = false;

  /// The reason of the last refusal.
  String? get error => _error;
  String? _error;

  bool get isBusy => _busy;
  bool _busy = false;

  /// Zero when a new code can be requested.
  int get secondsToResend => _secondsToResend;
  int _secondsToResend = 0;

  /// The customer is changing what was wrong.
  void corrected() {
    _codeIncomplete = false;
    _error = null;
    notifyListeners();
  }

  /// True once a new code is on its way.
  Future<bool> resend() async {
    if (_secondsToResend > 0) return false;
    final result = await send(requestCode);
    if (result == null) return false;
    if (result.isSuccess) _waitToResend();
    notifyListeners();
    return result.isSuccess;
  }

  /// Has the server mail another code.
  @protected
  Future<ApiResult<void>> requestCode();

  /// [send]s a complete [code] with [request].
  @protected
  Future<ApiResult<void>?> submit(
      String code, Future<ApiResult<void>> Function() request) async {
    if (_busy) return null;
    if (code.length != codeLength) {
      corrected();
      _codeIncomplete = true;
      notifyListeners();
      return null;
    }
    return send(request);
  }

  /// One request at a time; null when one is still answered.
  @protected
  Future<ApiResult<void>?> send(
      Future<ApiResult<void>> Function() request) async {
    if (_busy) return null;
    _busy = true;
    corrected();
    final result = await request();
    _busy = false;
    _error = result.errorMessage;
    notifyListeners();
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
