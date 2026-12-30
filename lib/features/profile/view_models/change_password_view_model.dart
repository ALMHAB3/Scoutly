import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../core/utils/validators.dart';
import '../data/profile_repository.dart';

enum PasswordProblem { missing, tooShort, different }

enum PasswordField {
  current,
  replacement,
  confirmation;

  /// [replacement] is what the confirmation must repeat.
  PasswordProblem? problem(String value, {required String replacement}) {
    if (value.isEmpty) return PasswordProblem.missing;
    return switch (this) {
      current => null,
      PasswordField.replacement => value.length < Validators.minPasswordLength
          ? PasswordProblem.tooShort
          : null,
      confirmation => value == replacement ? null : PasswordProblem.different,
    };
  }
}

class ChangePasswordViewModel extends ViewModel {
  ChangePasswordViewModel(
      {ProfileRepository profile = const ProfileRepository()})
      : _profile = profile;

  final ProfileRepository _profile;

  bool get isSaving => _saving;
  bool _saving = false;

  /// Null when nothing was sent.
  Future<ApiResult<void>?> change({
    required String current,
    required String replacement,
    required String confirmation,
  }) async {
    final wrong = {
      PasswordField.current: current,
      PasswordField.replacement: replacement,
      PasswordField.confirmation: confirmation,
    }.entries.any((entry) =>
        entry.key.problem(entry.value, replacement: replacement) != null);
    if (_saving || wrong) return null;
    _saving = true;
    notifyListeners();
    final result = await _profile.changePassword(
        current: current, newPassword: replacement);
    _saving = false;
    notifyListeners();
    return result;
  }
}
