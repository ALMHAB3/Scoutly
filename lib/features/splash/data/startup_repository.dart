import '../../../core/services/api_service.dart';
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
  UserModel? get user => ApiService.instance.currentUser;

  Future<bool> restoreSession() => ApiService.instance.restoreSession();

  /// The account as the device knows it, without asking the server.
  Future<bool> restoreSavedUser() => ApiService.instance.restoreSavedUser();

  Future<bool> wasOnboardingSeen() => const OnboardingRepository().wasSeen();

  /// The account's own data, by name.
  Map<String, Future<void> Function()> get savedData => {
        'favorites': FavoritesStore.instance.load,
        'notifications': NotificationsStore.instance.load,
        'price alerts': PriceAlertsStore.instance.load,
        'settings': UserSettingsSync.instance.pullAndApply,
      };
}
