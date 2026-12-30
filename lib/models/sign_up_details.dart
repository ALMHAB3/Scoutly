import 'package:image_picker/image_picker.dart' show XFile;

/// What a visitor filled in to open an account, kept until the code mailed to
/// [email] is entered.
class SignUpDetails {
  const SignUpDetails({
    required this.name,
    required this.email,
    required this.phone,
    required this.password,
    this.username,
    this.photo,
  });

  final String name;
  final String email;

  /// With the country code, such as +218912345678.
  final String phone;
  final String password;
  final String? username;
  final XFile? photo;
}
