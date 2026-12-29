import '../../../core/services/api_result.dart';
import '../../../core/utils/validators.dart';
import '../data/auth_repository.dart';
import 'sign_in_view_model.dart';

export 'sign_in_view_model.dart' show SocialAccount;

enum LoginProblem { invalidEmail, missingPassword }

class LoginViewModel extends SignInViewModel {
  LoginViewModel({AuthRepository auth = const AuthRepository()}) : super(auth);

  LoginProblem? problem({required String email, required String password}) {
    if (!Validators.isEmail(email)) return LoginProblem.invalidEmail;
    return password.isEmpty ? LoginProblem.missingPassword : null;
  }

  Future<ApiResult<void>?> signIn(
      {required String email, required String password}) async {
    if (problem(email: email, password: password) != null) return null;
    return send(() => auth.signIn(email: email.trim(), password: password));
  }
}
