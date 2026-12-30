import 'package:image_picker/image_picker.dart';

import '../../../core/services/api_result.dart';
import '../../../core/utils/validators.dart';
import '../../../models/country_phone_option.dart';
import '../data/auth_repository.dart';
import 'sign_in_view_model.dart';

export 'sign_in_view_model.dart' show SocialAccount;

enum RegisterField {
  name,
  username,
  email,
  phone,
  password,
  confirmation,
  terms
}

/// Fills and sends the form of a new account.
class RegisterViewModel extends SignInViewModel {
  RegisterViewModel({AuthRepository auth = const AuthRepository()})
      : super(auth);

  XFile? _photo;
  CountryPhoneOption _country = CountryPhoneOption.supported.first;
  bool _agreed = false;
  bool _usernameTaken = false;
  Set<RegisterField> _problems = {};

  /// The fields that were wrong when the form was sent and are untouched since.
  Set<RegisterField> get problems => _problems;

  /// The user name is well written, but another account has it.
  bool get isUsernameTaken => _usernameTaken;

  XFile? get photo => _photo;
  set photo(XFile? photo) {
    _photo = photo;
    notifyListeners();
  }

  /// Whose phone numbers the phone field takes.
  CountryPhoneOption get country => _country;
  set country(CountryPhoneOption country) {
    _country = country;
    corrected(RegisterField.phone);
  }

  /// To the terms and the privacy policy.
  bool get agreed => _agreed;
  set agreed(bool agreed) {
    _agreed = agreed;
    corrected(RegisterField.terms);
  }

  /// The customer is changing this field.
  void corrected(RegisterField field) {
    _problems = _problems.difference({field});
    if (field == RegisterField.username) _usernameTaken = false;
    notifyListeners();
  }

  Future<ApiResult<void>?> register({
    required String name,
    required String username,
    required String email,
    required String phone,
    required String password,
    required String confirmation,
  }) async {
    if (isBusy) return null;
    _usernameTaken = false;
    _problems = {
      if (name.trim().length < 2) RegisterField.name,
      if (!Validators.isUsernameOrEmpty(username)) RegisterField.username,
      if (!Validators.isEmail(email)) RegisterField.email,
      if (!_country.accepts(phone)) RegisterField.phone,
      if (password.length < Validators.minPasswordLength)
        RegisterField.password,
      if (confirmation != password) RegisterField.confirmation,
      if (!_agreed) RegisterField.terms,
    };
    if (_problems.isNotEmpty) {
      notifyListeners();
      return null;
    }
    final handle = username.trim().toLowerCase();
    final result = await send(() => auth.register(
          name: name.trim(),
          email: email.trim(),
          phone: '+${_country.dialCode}$phone',
          password: password,
          username: handle.isEmpty ? null : handle,
          photo: _photo,
        ));
    if (result != null && auth.problemOf(result) == AuthProblem.usernameTaken) {
      _usernameTaken = true;
      _problems = {RegisterField.username};
      notifyListeners();
    }
    return result;
  }
}
