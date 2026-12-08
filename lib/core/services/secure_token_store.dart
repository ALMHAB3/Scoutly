import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the sign-in token in the platform's encrypted store (Keychain on
/// iOS, Keystore-backed storage on Android) instead of plain preferences.
///
/// Older app versions kept the token in SharedPreferences. The first read
/// moves it across and deletes the plain copy, so nobody is signed out by
/// the update.
class SecureTokenStore {
  SecureTokenStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  /// Where the token lived before; also the key in the secure store.
  static const String key = 'auth_token';

  Future<String?> read() async {
    try {
      final stored = await _storage.read(key: key);
      if (stored != null && stored.isNotEmpty) return stored;
      return await _moveFromPreferences();
    } on MissingPluginException {
      return _readPreferences();
    } on PlatformException catch (error) {
      // A corrupted keystore entry (for example after a backup restore on a
      // new device) can't be decrypted. Drop it; the user signs in again.
      debugPrint('Secure token read failed: $error');
      await _deleteSecure();
      return null;
    }
  }

  Future<void> write(String token) async {
    try {
      await _storage.write(key: key, value: token);
      await _removePreferences();
    } on MissingPluginException {
      // Only where no secure store exists (widget tests on the host VM).
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, token);
    }
  }

  Future<void> clear() async {
    await _deleteSecure();
    await _removePreferences();
  }

  Future<String?> _moveFromPreferences() async {
    final legacy = await _readPreferences();
    if (legacy == null || legacy.isEmpty) return null;
    await _storage.write(key: key, value: legacy);
    await _removePreferences();
    return legacy;
  }

  Future<String?> _readPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  Future<void> _removePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  Future<void> _deleteSecure() async {
    try {
      await _storage.delete(key: key);
    } on MissingPluginException {
      // Nothing to delete without a secure store.
    } on PlatformException catch (error) {
      debugPrint('Secure token delete failed: $error');
    }
  }
}
