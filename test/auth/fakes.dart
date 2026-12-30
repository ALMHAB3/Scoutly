import 'dart:async';

import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/auth/data/auth_repository.dart';
import 'package:scoutly/models/sign_up_details.dart';

/// Answers as told and remembers what it was asked.
class FakeAuthRepository implements AuthRepository {
  ApiResult<void> answer = ApiResult.success();
  ApiResult<void>? socialAnswer = ApiResult.success();
  AuthProblem? problem;

  /// Answers come only once this is completed.
  Completer<void>? wait;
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
    await wait?.future;
    return answer;
  }

  @override
  bool offersSocialSignIn = false;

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
  Future<ApiResult<void>> sendSignUpCode(String email, {String? username}) =>
      _answer('sendSignUpCode $email $username');

  @override
  Future<ApiResult<void>> register(SignUpDetails details,
          {required String code}) =>
      _answer('register ${details.name} ${details.email} ${details.phone} '
          '${details.password} ${details.username} ${details.photo?.name} '
          '$code');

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
