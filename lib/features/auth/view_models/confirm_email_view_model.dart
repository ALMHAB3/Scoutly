import '../../../core/services/api_result.dart';
import '../../../models/sign_up_details.dart';
import '../data/auth_repository.dart';
import 'email_code_view_model.dart';

/// Opens the account of [details] with the code that was mailed to its email.
class ConfirmEmailViewModel extends EmailCodeViewModel {
  ConfirmEmailViewModel(this.details,
      {AuthRepository auth = const AuthRepository()})
      : super(details.email, auth);

  final SignUpDetails details;

  /// Someone else took the user name while the code was on its way.
  bool get isUsernameTaken => _usernameTaken;
  bool _usernameTaken = false;

  /// Null when nothing was sent.
  Future<ApiResult<void>?> confirm(String code) async {
    final result = await submit(code, () => auth.register(details, code: code));
    _usernameTaken =
        result != null && auth.problemOf(result) == AuthProblem.usernameTaken;
    return result;
  }

  @override
  Future<ApiResult<void>> requestCode() =>
      auth.sendSignUpCode(email, username: details.username);
}
