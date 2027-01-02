import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../data/startup_repository.dart';

enum StartScreen { onboarding, signIn, home, partnerDashboard, adminDashboard }

/// Restores the session and decides which screen comes first. Nothing here may
/// keep the customer waiting for long: what does not answer is left out.
class SplashViewModel extends ViewModel {
  SplashViewModel({StartupRepository startup = const StartupRepository()})
      : _startup = startup;

  final StartupRepository _startup;

  /// The first screen, not before `intro` is over.
  Future<StartScreen> start({required Future<void> intro}) async {
    final (_, signedIn, introduced) = await (
      intro,
      _orFalse(
          'Session restoration',
          () => _startup.restoreSession().timeout(const Duration(seconds: 8),
              onTimeout: _startup.restoreSavedUser)),
      _orFalse(
          'Onboarding state',
          () =>
              _startup.wasOnboardingSeen().timeout(const Duration(seconds: 4))),
    ).wait;
    if (!signedIn) {
      return introduced ? StartScreen.signIn : StartScreen.onboarding;
    }
    // Read before the account was known, so they are read again.
    await Future.wait([
      for (final MapEntry(key: name, value: load) in _startup.savedData.entries)
        _orFalse('Loading $name', () async {
          await load().timeout(const Duration(seconds: 5));
          return true;
        }),
    ]);
    // Before home, which can ask for the location: a phone shows one question
    // at a time.
    await _orFalse('The question about messages', () async {
      await _startup.allowMessages();
      return true;
    });
    final user = _startup.user;
    if (user?.isAdmin == true) return StartScreen.adminDashboard;
    if (user?.isPartner == true) return StartScreen.partnerDashboard;
    return StartScreen.home;
  }

  static Future<bool> _orFalse(
      String step, Future<bool> Function() read) async {
    try {
      return await read();
    } catch (error) {
      debugPrint('$step was skipped: $error');
      return false;
    }
  }
}
