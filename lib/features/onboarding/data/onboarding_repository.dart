import 'package:shared_preferences/shared_preferences.dart';

/// Whether this device has shown the introduction.
class OnboardingRepository {
  const OnboardingRepository();

  static const seenKey = 'onboarding_seen';

  Future<bool> wasSeen() async =>
      (await SharedPreferences.getInstance()).getBool(seenKey) ?? false;

  Future<void> markSeen() async =>
      (await SharedPreferences.getInstance()).setBool(seenKey, true);
}
