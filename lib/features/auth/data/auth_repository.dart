import 'package:image_picker/image_picker.dart';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/services/social_auth_service.dart';
import '../../../core/services/user_settings_sync.dart';
import '../../../global_widgets/locale_controller.dart';
import '../../../l10n/app_localizations.dart';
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

  static ApiService get _api => ApiService.instance;

  bool get offersSocialSignIn => ApiService.socialAuthConfigured;

  /// The preview server accepts a fixed code instead of sending one.
  bool get isDemoReset => _api.isDemoPasswordResetEnabled;

  Future<ApiResult<void>> signIn(
          {required String email, required String password}) =>
      _thenLoad(() => _api.login(email: email, password: password));

  /// Null when the customer closed the window of Google or Apple.
  Future<ApiResult<void>?> signInWith(SocialAccount account) async {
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
    final token = idToken;
    return _thenLoad(
        () => _api.loginWithSocial(provider: account.name, idToken: token));
  }

  Future<ApiResult<void>> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    String? username,
    XFile? photo,
  }) =>
      _thenLoad(() => _api.register(
            name: name,
            email: email,
            phone: phone,
            password: password,
            username: username,
            photo: photo,
          ));

  Future<ApiResult<void>> sendResetCode(String email) =>
      _api.sendResetCode(email: email);

  Future<ApiResult<void>> verifyResetCode(
          {required String email, required String code}) =>
      _api.verifyResetCode(email: email, code: code);

  Future<ApiResult<void>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) =>
      _api.resetPassword(email: email, code: code, newPassword: newPassword);

  /// The device is signed out even when the server could not be told, so the
  /// next account must not see this one's data.
  Future<void> signOut() async {
    try {
      await PushNotificationService.instance.detachTokenFromCurrentUser();
      await _api.logout();
    } finally {
      forgetAccount();
    }
  }

  /// The server's reasons reach the app as translated text only, so two of
  /// them are recognised by it.
  AuthProblem? problemOf(ApiResult<void> result) {
    final l10n = lookupAppLocalizations(LocaleController.instance.locale);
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

  /// Loads the data of the account that has just signed in.
  static Future<ApiResult<void>> _thenLoad(
      Future<ApiResult<Object?>> Function() signIn) async {
    try {
      final result = await signIn();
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
