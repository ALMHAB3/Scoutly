import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../data/onboarding_repository.dart';

/// The pages a new customer sees before signing in.
class OnboardingViewModel extends ViewModel {
  OnboardingViewModel({
    OnboardingRepository onboarding = const OnboardingRepository(),
  }) : _onboarding = onboarding;

  static const pageCount = 3;

  final OnboardingRepository _onboarding;

  int get page => _page;
  int _page = 0;

  bool get isLast => _page == pageCount - 1;

  bool get isFinishing => _finishing;
  bool _finishing = false;

  void showPage(int page) {
    _page = page;
    notifyListeners();
  }

  /// Remembers that the pages were seen; false when that is happening already.
  Future<bool> finish() async {
    if (_finishing) return false;
    _finishing = true;
    try {
      await _onboarding.markSeen().timeout(const Duration(seconds: 4));
    } catch (error) {
      // A browser may refuse storage. That must not keep the customer here.
      debugPrint('Could not persist onboarding completion: $error');
    }
    return true;
  }
}
