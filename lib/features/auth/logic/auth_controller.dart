import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/services/social_auth_service.dart';
import '../../../features/favorites/logic/favorites_controller.dart';
import '../../../features/notifications/logic/notifications_store.dart';
import '../../../features/price_alerts/logic/price_alerts_store.dart';
import '../../../core/services/user_settings_sync.dart';
import '../../../models/user_model.dart';

/// كل منطق المصادقة — الشاشات تستمع عبر ListenableBuilder ولا تتحدث مع
/// ApiService مباشرةً. استخدم دوال الـ "await" ثم افحص القيمة المُرجَعة.
class AuthController extends ChangeNotifier {
  final ApiService _api;

  AuthController({ApiService? api}) : _api = api ?? ApiService.instance;

  // ── State ────────────────────────────────────────────────────────────────
  bool isLoading = false;
  String? errorMessage;
  UserModel? currentUser;

  // ── Auth methods ─────────────────────────────────────────────────────────

  Future<bool> login({required String email, required String password}) {
    return _run(() async {
      final r = await _api.login(email: email, password: password);
      if (r.isSuccess) {
        await _signedIn(r.data);
      }
      return r;
    });
  }

  Future<bool> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    String? username,
    XFile? photo,
  }) {
    return _run(() async {
      final r = await _api.register(
          name: name,
          email: email,
          phone: phone,
          password: password,
          username: username,
          photo: photo);
      if (r.isSuccess) {
        await _signedIn(r.data);
      }
      return r;
    });
  }

  /// بيرجع true لو نجح الدخول، false لو فشل **أو** المستخدم لغى العملية
  /// بنفسه (زي ما يقفل نافذة اختيار حساب جوجل) — في الحالة التانية مفيش
  /// داعي نوري رسالة خطأ، فالشاشة بتتصرف حسب errorMessage لو null.
  Future<bool> loginWithGoogle() {
    return _run(() async {
      final idToken = await SocialAuthService.instance.signInWithGoogle();
      if (idToken == null) return ApiResult.failure('');
      final r =
          await _api.loginWithSocial(provider: 'google', idToken: idToken);
      if (r.isSuccess) {
        await _signedIn(r.data);
      }
      return r;
    });
  }

  Future<bool> loginWithApple() {
    return _run(() async {
      final idToken = await SocialAuthService.instance.signInWithApple();
      if (idToken == null) return ApiResult.failure('');
      final r = await _api.loginWithSocial(provider: 'apple', idToken: idToken);
      if (r.isSuccess) {
        await _signedIn(r.data);
      }
      return r;
    });
  }

  Future<bool> sendResetCode({required String email}) {
    return _run(() => _api.sendResetCode(email: email));
  }

  Future<bool> verifyResetCode({
    required String email,
    required String code,
  }) {
    return _run(() => _api.verifyResetCode(email: email, code: code));
  }

  Future<bool> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _run(() => _api.resetPassword(
          email: email,
          code: code,
          newPassword: newPassword,
        ));
  }

  Future<bool> logout() {
    return _run(() async {
      await PushNotificationService.instance.detachTokenFromCurrentUser();
      final r = await _api.logout();
      // The device is signed out even when the server could not be told, so
      // the next account must not see this one's data.
      currentUser = null;
      clearUserStores();
      return r;
    });
  }

  static void clearUserStores() {
    FavoritesController.instance.clear();
    NotificationsStore.instance.clear();
    PriceAlertsStore.instance.clear();
  }

  // ── Helper ───────────────────────────────────────────────────────────────

  /// Loads the data of the account that has just signed in.
  Future<void> _signedIn(UserModel? user) async {
    currentUser = user;
    await FavoritesController.instance.load();
    await NotificationsStore.instance.load();
    await PriceAlertsStore.instance.load();
    await UserSettingsSync.instance.pullAndApply();
    await PushNotificationService.instance.syncTokenWithBackend();
  }

  Future<bool> _run<T>(Future<ApiResult<T>> Function() fn) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final result = await fn();
      errorMessage = result.isFailure ? result.errorMessage : null;
      return result.isSuccess;
    } catch (e) {
      errorMessage = userErrorText(e);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
