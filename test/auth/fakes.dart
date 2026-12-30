import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/auth/data/auth_repository.dart';

/// Answers as told and remembers what it was asked.
class FakeAuthRepository implements AuthRepository {
  ApiResult<void> answer = ApiResult.success();
  ApiResult<void>? socialAnswer = ApiResult.success();
  AuthProblem? problem;
  final calls = <String>[];

  void fail([String message = 'refused', AuthProblem? because]) {
    answer = ApiResult.failure(message);
    problem = because;
  }

  void succeed() {
    answer = ApiResult.success();
    problem = null;
  }

  Future<ApiResult<void>> _answer(String call) async {
    calls.add(call);
    return answer;
  }

  @override
  bool offersSocialSignIn = false;
  @override
  bool isDemoReset = false;

  @override
  Future<ApiResult<void>> signIn(
          {required String email, required String password}) =>
      _answer('signIn $email $password');

  @override
  Future<ApiResult<void>?> signInWith(SocialAccount account) async {
    calls.add('signInWith ${account.name}');
    return socialAnswer;
  }

  @override
  Future<ApiResult<void>> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    String? username,
    XFile? photo,
  }) =>
      _answer('register $name $email $phone $password $username '
          '${photo?.name}');

  @override
  Future<ApiResult<void>> sendResetCode(String email) =>
      _answer('sendResetCode $email');

  @override
  Future<ApiResult<void>> verifyResetCode(
          {required String email, required String code}) =>
      _answer('verifyResetCode $email $code');

  @override
  Future<ApiResult<void>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) =>
      _answer('resetPassword $email $code $newPassword');

  @override
  Future<void> signOut() => _answer('signOut');

  @override
  AuthProblem? problemOf(ApiResult<void> result) =>
      result.isFailure ? problem : null;
}
