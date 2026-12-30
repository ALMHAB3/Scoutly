import 'package:image_picker/image_picker.dart';

import '../../../core/services/api_result.dart';
import '../../../core/utils/validators.dart';
import '../../../models/country_phone_option.dart';
import '../../../models/sign_up_details.dart';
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

/// Fills the form of a new account and has a code sent to its email.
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

  /// [enterCode] opens the page that takes the code and opens the account; until
  /// it closes, nothing more is sent. It answers whether the user name turned
  /// out to be taken.
  Future<ApiResult<void>?> submit({
    required String name,
    required String username,
    required String email,
    required String phone,
    required String password,
    required String confirmation,
    required Future<bool> Function(SignUpDetails details) enterCode,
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
    final details = SignUpDetails(
      name: name.trim(),
      email: email.trim(),
      phone: '+${_country.dialCode}$phone',
      password: password,
      username: handle.isEmpty ? null : handle,
      photo: _photo,
    );
    var taken = false;
    final result = await send(() async {
      final sent =
          await auth.sendSignUpCode(details.email, username: details.username);
      taken = sent.isSuccess
          ? await enterCode(details)
          : auth.problemOf(sent) == AuthProblem.usernameTaken;
      return sent;
    });
    if (taken) {
      _usernameTaken = true;
      _problems = {RegisterField.username};
      notifyListeners();
    }
    return result;
  }
}
