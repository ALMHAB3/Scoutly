import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../data/auth_repository.dart';

export '../data/auth_repository.dart' show SocialAccount;

/// What signing in and signing up share. The answers are null when nothing
/// was sent or the customer changed their mind.
abstract class SignInViewModel extends ViewModel {
  SignInViewModel(this.auth);

  @protected
  final AuthRepository auth;

  bool get isBusy => _busy;
  bool _busy = false;

  bool get offersSocialSignIn => auth.offersSocialSignIn;

  Future<ApiResult<void>?> signInWith(SocialAccount account) =>
      send(() => auth.signInWith(account));

  /// One request at a time.
  @protected
  Future<ApiResult<void>?> send(
      Future<ApiResult<void>?> Function() request) async {
    if (_busy) return null;
    _busy = true;
    notifyListeners();
    final result = await request();
    _busy = false;
    notifyListeners();
    return result;
  }
}
