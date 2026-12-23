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

  static const String _refreshKey = 'auth_refresh_token';
  static const String _expiryKey = 'auth_token_expires_at';

  /// Saves a sign-in or a renewal. A server without refresh tokens sends
  /// only [token]; then nothing of an earlier session may stay behind.
  Future<void> writeSession(String token,
      {String? refreshToken, DateTime? expiresAt}) async {
    // The refresh token first: if the app dies in between, the old access
    // token with the new refresh token can still be renewed.
    await _writeOrDelete(_refreshKey, refreshToken);
    await _writeOrDelete(_expiryKey,
        refreshToken == null ? null : expiresAt?.toUtc().toIso8601String());
    await write(token);
  }

  /// Null when the session can't be renewed.
  Future<String?> readRefreshToken() => _readExtra(_refreshKey);

  Future<DateTime?> readExpiry() async =>
      DateTime.tryParse(await _readExtra(_expiryKey) ?? '');

  /// Drops a refresh token the server no longer accepts.
  Future<void> forgetRefreshToken() async {
    await _deleteSecure(_refreshKey);
    await _deleteSecure(_expiryKey);
  }

  Future<String?> _readExtra(String name) async {
    try {
      return await _storage.read(key: name);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      debugPrint('Secure token read failed: $error');
      return null;
    }
  }

  Future<void> _writeOrDelete(String name, String? value) async {
    if (value == null) return _deleteSecure(name);
    try {
      await _storage.write(key: name, value: value);
    } on MissingPluginException {
      // Without a secure store the session simply can't be renewed.
    }
  }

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
      await _deleteSecure(key);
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
    await forgetRefreshToken();
    await _deleteSecure(key);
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

  Future<void> _deleteSecure(String name) async {
    try {
      await _storage.delete(key: name);
    } on MissingPluginException {
      // Nothing to delete without a secure store.
    } on PlatformException catch (error) {
      debugPrint('Secure token delete failed: $error');
    }
  }
}
