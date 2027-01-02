import 'package:dio/dio.dart' show DioException;
import 'package:flutter/foundation.dart';

import '../../../core/api/session.dart';
import '../../../core/data/account_repository.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/services/user_settings_sync.dart';
import '../../../models/user_model.dart';
import '../../favorites/data/favorites_store.dart';
import '../../notifications/data/notifications_store.dart';
import '../../onboarding/data/onboarding_repository.dart';
import '../../price_alerts/data/price_alerts_store.dart';

/// What the app reads before it knows which screen comes first.
class StartupRepository {
  const StartupRepository();

  /// The account that is signed in.
  UserModel? get user => _session.user;

  static Session get _session => Session.instance;

  /// Whether an account is signed in, as the server knows it now.
  Future<bool> restoreSession() async {
    if (await _session.tokens.read() == null) return false;
    try {
      final user = await const AccountRepository().read();
      _session.user = user;
      await _session.remember(user);
      return true;
    } on DioException catch (error) {
      // Only the server can end the session; being offline must not.
      if (error.response?.statusCode == 401) {
        await _session.tokens.clear();
        return false;
      }
      return restoreSavedUser();
    } catch (error) {
      debugPrint('Session check failed: $error');
      return restoreSavedUser();
    }
  }

  /// The account as the device knows it, without asking the server.
  Future<bool> restoreSavedUser() => _session.restoreSavedUser();

  Future<bool> wasOnboardingSeen() => const OnboardingRepository().wasSeen();

  /// The account's own data, by name.
  Map<String, Future<void> Function()> get savedData => {
        'favorites': FavoritesStore.instance.load,
        'notifications': NotificationsStore.instance.load,
        'price alerts': PriceAlertsStore.instance.load,
        'settings': UserSettingsSync.instance.pullAndApply,
      };

  /// Brings the account's messages to this phone. The phone can ask the
  /// customer first, who has a minute to answer.
  Future<void> allowMessages() =>
      PushNotificationService.instance.syncTokenWithBackend();
}
