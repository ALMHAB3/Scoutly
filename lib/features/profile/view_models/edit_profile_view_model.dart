import 'package:image_picker/image_picker.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../core/utils/validators.dart';
import '../../../models/user_model.dart';
import '../data/profile_repository.dart';

enum ProfileField { name, username, phone }

enum ProfileFieldProblem { missing, invalid }

class EditProfileViewModel extends ViewModel {
  EditProfileViewModel({ProfileRepository profile = const ProfileRepository()})
      : _profile = profile;

  final ProfileRepository _profile;

  UserModel? get user => _profile.user;

  /// Replaces the present photo when one was chosen.
  XFile? photo;

  bool get isSaving => _saving;
  bool _saving = false;

  ProfileFieldProblem? problem(ProfileField field, String value) {
    final text = value.trim();
    // A user name is optional until one is chosen.
    if (text.isEmpty) {
      return field == ProfileField.username && user?.username == null
          ? null
          : ProfileFieldProblem.missing;
    }
    final valid = switch (field) {
      ProfileField.name => text.length >= 2,
      ProfileField.username => Validators.isUsernameOrEmpty(text),
      ProfileField.phone => Validators.isPhone(text),
    };
    return valid ? null : ProfileFieldProblem.invalid;
  }

  /// Null when nothing was sent.
  Future<ApiResult<void>?> save({
    required String name,
    required String username,
    required String phone,
  }) async {
    if (_saving ||
        problem(ProfileField.name, name) != null ||
        problem(ProfileField.username, username) != null ||
        problem(ProfileField.phone, phone) != null) {
      return null;
    }
    _saving = true;
    notifyListeners();
    final handle = username.trim().toLowerCase();
    final result = await _profile.update(
      name: name.trim(),
      phone: phone.trim(),
      username: handle.isEmpty || handle == user?.username ? null : handle,
      photo: photo,
    );
    _saving = false;
    notifyListeners();
    return result;
  }
}
