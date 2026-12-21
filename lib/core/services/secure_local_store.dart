import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Personal data kept on the device (the signed-in profile, Scoutly AI chat
/// history) lives in the platform's encrypted store: Keychain on iOS,
/// Keystore-backed storage on Android.
///
/// Older app versions kept this data in plain SharedPreferences. The first
/// read moves it across and deletes the plain copy, so nothing is lost by
/// the update. Where no secure store exists (widget tests on the host VM)
/// plain preferences are used instead.
class SecureLocalStore {
  SecureLocalStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static final SecureLocalStore instance = SecureLocalStore();

  final FlutterSecureStorage _storage;

  Future<String?> read(String key) async {
    try {
      final stored = await _storage.read(key: key);
      if (stored != null) return stored;
      final legacy = await _readPreferences(key);
      if (legacy == null) return null;
      await _storage.write(key: key, value: legacy);
      await _removePreferences(key);
      return legacy;
    } on MissingPluginException {
      return _readPreferences(key);
    } on PlatformException catch (error) {
      // An entry that can no longer be decrypted (for example after a
      // backup restore on a new device) is dropped.
      debugPrint('Secure local read failed: $error');
      await _deleteSecure(key);
      return null;
    }
  }

  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
      await _removePreferences(key);
    } on MissingPluginException {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    }
  }

  Future<void> delete(String key) async {
    await _deleteSecure(key);
    await _removePreferences(key);
  }

  /// A list of strings, stored as one JSON array.
  Future<List<String>> readList(String key) async {
    final raw = await read(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => e.toString()).toList();
    } on FormatException {
      return [];
    }
  }

  Future<void> writeList(String key, List<String> values) =>
      write(key, jsonEncode(values));

  /// Reads a plain copy left by an older version: a string, or a string
  /// list (chat history), which is turned into a JSON array.
  Future<String?> _readPreferences(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(key);
    if (value is String) return value;
    if (value is List) return jsonEncode(value.map((e) => e.toString()).toList());
    return null;
  }

  Future<void> _removePreferences(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  Future<void> _deleteSecure(String key) async {
    try {
      await _storage.delete(key: key);
    } on MissingPluginException {
      // Nothing to delete without a secure store.
    } on PlatformException catch (error) {
      debugPrint('Secure local delete failed: $error');
    }
  }
}
