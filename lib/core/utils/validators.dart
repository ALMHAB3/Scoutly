/// What the server accepts in the fields of an account.
abstract class Validators {
  static const minPasswordLength = 8;

  static bool isEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());

  /// Empty is allowed: the name is optional.
  static bool isUsernameOrEmpty(String value) {
    final name = value.trim();
    return name.isEmpty ||
        RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{3,19}$').hasMatch(name);
  }

  static bool isPhone(String value) => RegExp(r'^\+?[0-9]{9,15}$')
      .hasMatch(value.trim().replaceAll(' ', ''));
}
