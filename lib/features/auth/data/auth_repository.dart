import 'package:dio/dio.dart' show Dio, FormData, Options, Response;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_errors.dart';
import '../../../core/api/photo_part.dart';
import '../../../core/api/session.dart';
import '../../../core/services/api_result.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/services/social_auth_service.dart';
import '../../../core/services/user_settings_sync.dart';
import '../../favorites/data/favorites_store.dart';
import '../../notifications/data/notifications_store.dart';
import '../../price_alerts/data/price_alerts_store.dart';

enum SocialAccount { google, apple }

/// Refusals that need more than showing the server's reason.
enum AuthProblem { usernameTaken, invalidResetCode }

/// Signing in, signing up and signing out, and the account's data that comes
/// and goes with them.
class AuthRepository {
  const AuthRepository();

  static ApiClient get _api => ApiClient.instance;

  /// Neither Google nor Apple is set up for the app yet.
  static const socialSignInConfigured = false;

  /// Tells the server this app version can renew its session, so sign-in may
  /// answer with a short access token and a refresh token.
  static final _renewable = Options(headers: {'X-Session-Refresh': '1'});

  static const _demoResetCode = '123456';

  bool get offersSocialSignIn => socialSignInConfigured;

  /// The preview takes a fixed code instead of sending one. It never calls
  /// the server nor changes a real account.
  bool get isDemoReset => kIsWeb && isDemoHost(Uri.base.host);

  /// Whether [host] is a preview; published addresses are not.
  static bool isDemoHost(String host) {
    final name = host.trim().toLowerCase();
    return name == 'localhost' ||
        name == '127.0.0.1' ||
        name.endsWith('.replit.dev');
  }

  Future<ApiResult<void>> signIn(
          {required String email, required String password}) =>
      _start((http) => http.post('/auth/login',
          data: {'email': email, 'password': password}, options: _renewable));

  /// Null when the customer closed the window of Google or Apple. The server
  /// checks the token with them; the app cannot do that itself.
  Future<ApiResult<void>?> signInWith(SocialAccount account) async {
    if (!socialSignInConfigured) {
      return ApiResult.failure(currentTexts.errorSocialSignInUnavailable);
    }
    final String? idToken;
    try {
      idToken = switch (account) {
        SocialAccount.google =>
          await SocialAuthService.instance.signInWithGoogle(),
        SocialAccount.apple =>
          await SocialAuthService.instance.signInWithApple(),
      };
    } catch (error) {
      return ApiResult.failure(userErrorText(error));
    }
    if (idToken == null) return null;
    return _start((http) => http.post('/auth/social-login',
        data: {'provider': account.name, 'id_token': idToken}));
  }

  Future<ApiResult<void>> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    String? username,
    XFile? photo,
  }) =>
      _start((http) async => http.post(
            '/auth/register',
            data: FormData.fromMap({
              'name': name,
              'email': email,
              'phone': phone,
              'password': password,
              'password_confirmation': password,
              if (username != null) 'username': username,
              if (photo != null) 'photo': await photoPart(photo),
            }),
            options: _renewable,
          ));

  Future<ApiResult<void>> sendResetCode(String email) async {
    if (isDemoReset) return ApiResult.success();
    return _api.send(
        (http) => http.post('/auth/forgot-password', data: {'email': email}));
  }

  Future<ApiResult<void>> verifyResetCode(
      {required String email, required String code}) async {
    if (isDemoReset) return _checkDemoCode(code);
    return _api.send((http) =>
        http.post('/auth/verify-code', data: {'email': email, 'code': code}));
  }

  Future<ApiResult<void>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (isDemoReset) return _checkDemoCode(code);
    return _api.send((http) => http.post('/auth/reset-password', data: {
          'email': email,
          'code': code,
          'password': newPassword,
          'password_confirmation': newPassword,
        }));
  }

  static ApiResult<void> _checkDemoCode(String code) => code == _demoResetCode
      ? ApiResult.success()
      : ApiResult.failure(currentTexts.errorResetCodeInvalid);

  /// The device is signed out even when the server could not be told, so the
  /// next account must not see this one's data.
  Future<void> signOut() async {
    try {
      await PushNotificationService.instance.detachTokenFromCurrentUser();
      await _api.send((http) async {
        try {
          await http.post('/auth/logout');
        } finally {
          await Session.instance.end();
        }
      });
    } finally {
      forgetAccount();
    }
  }

  /// The server's reasons reach the app as translated text only, so two of
  /// them are recognised by it.
  AuthProblem? problemOf(ApiResult<void> result) {
    final l10n = currentTexts;
    final reason = result.errorMessage;
    if (reason == l10n.usernameTaken) return AuthProblem.usernameTaken;
    if (reason == l10n.errorResetCodeInvalid) {
      return AuthProblem.invalidResetCode;
    }
    return null;
  }

  /// Drops the account's data from memory.
  static void forgetAccount() {
    FavoritesStore.instance.clear();
    NotificationsStore.instance.clear();
    PriceAlertsStore.instance.clear();
  }

  /// Signs in with the answer to [ask], and loads the data of the account.
  static Future<ApiResult<void>> _start(
      Future<Response<dynamic>> Function(Dio http) ask) async {
    try {
      final result = await _api.send((http) async {
        final answer = await ask(http);
        await Session.instance.start(answer.data as Map<String, dynamic>);
      });
      if (result.isSuccess) {
        await FavoritesStore.instance.load();
        await NotificationsStore.instance.load();
        await PriceAlertsStore.instance.load();
        await UserSettingsSync.instance.pullAndApply();
        await PushNotificationService.instance.syncTokenWithBackend();
      }
      return result;
    } catch (error) {
      return ApiResult.failure(userErrorText(error));
    }
  }
}
