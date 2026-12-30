import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../models/user_model.dart';
import '../services/secure_local_store.dart';
import '../services/secure_token_store.dart';

/// Who is signed in on this device, and the tokens that prove it.
class Session {
  Session._();
  static final Session instance = Session._();

  static const _userKey = 'local_current_user';

  /// Kept encrypted (Keychain or Keystore), never in plain preferences.
  final SecureTokenStore tokens = SecureTokenStore();

  /// Null for a guest.
  UserModel? user;

  /// Called once when the server does not accept the session any more.
  VoidCallback? onExpired;

  /// Favorites, price alerts, notifications and settings are kept on the
  /// server for customers only.
  bool get savesOnServer => user?.role == 'customer';

  /// Where an account's talks with Scoutly AI are kept on the device.
  static String chatHistoryKey(String? email) =>
      'zen_chat_history_${email ?? 'guest'}';

  /// Signs in the account of [answer], what the server sent to a sign-in.
  Future<void> start(Map<String, dynamic> answer) async {
    final account = UserModel.fromJson(answer['user'] as Map<String, dynamic>);
    await saveTokens(answer);
    await remember(account);
    user = account;
  }

  Future<void> saveTokens(Map<String, dynamic> answer) {
    final seconds = answer['expires_in'];
    return tokens.writeSession(
      answer['token'] as String,
      refreshToken: answer['refresh_token'] as String?,
      expiresAt: seconds is num
          ? DateTime.now().add(Duration(seconds: seconds.toInt()))
          : null,
    );
  }

  /// Keeps [account] on the device for a start without a connection.
  Future<void> remember(UserModel account) =>
      SecureLocalStore.instance.write(_userKey, jsonEncode(account.toJson()));

  /// Opens the app as the account last seen on this device while the server
  /// cannot be asked. Every request is still checked by the server.
  Future<bool> restoreSavedUser() async {
    if (await tokens.read() == null) return false;
    try {
      user ??= await _savedUser();
    } catch (error) {
      debugPrint('The saved account could not be read: $error');
    }
    return user != null;
  }

  Future<UserModel?> _savedUser() async {
    final saved = await SecureLocalStore.instance.read(_userKey);
    if (saved == null) return null;
    return UserModel.fromJson(jsonDecode(saved) as Map<String, dynamic>);
  }

  /// Signs out on this device, even when a part of it cannot be deleted.
  Future<void> end() async {
    try {
      await tokens.clear();
    } finally {
      try {
        await _forgetUser();
      } finally {
        user = null;
      }
    }
  }

  /// The next person on the device must see neither the profile nor the talks
  /// of this account.
  Future<void> _forgetUser() async {
    final email = user?.email;
    await SecureLocalStore.instance.delete(_userKey);
    if (email != null) {
      await SecureLocalStore.instance.delete(chatHistoryKey(email));
    }
  }
}
