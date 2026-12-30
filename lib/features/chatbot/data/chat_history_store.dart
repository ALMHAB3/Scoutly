import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/services/api_service.dart';
import '../../../core/services/secure_local_store.dart';
import '../../../models/chat.dart';

/// The talks of the signed-in account, kept on this device only.
class ChatHistoryStore {
  const ChatHistoryStore();

  static const _limit = 20;

  static SecureLocalStore get _store => SecureLocalStore.instance;

  /// Each account has its own talks.
  static String get _key =>
      ApiService.chatHistoryKey(ApiService.instance.currentUser?.email);

  /// The newest talk first.
  Future<List<ChatSession>> sessions() => _read(_key);

  Future<List<ChatSession>> _read(String key) async => [
        for (final text in await _store.readList(key))
          if (_parse(text) case final session?) session,
      ];

  /// Null for a talk that cannot be read, which must not hide the others.
  static ChatSession? _parse(String text) {
    try {
      return ChatSession.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } catch (error) {
      debugPrint('A saved talk could not be read: ${error.runtimeType}');
      return null;
    }
  }

  /// Keeps [session] in the place of its older copy.
  Future<void> save(ChatSession session) => _change((others) => [
        session,
        ...others.where((other) => other.id != session.id),
      ]);

  Future<void> delete(String id) =>
      _change((all) => all.where((session) => session.id != id));

  Future<void> _change(
      Iterable<ChatSession> Function(List<ChatSession> sessions) change) async {
    final key = _key;
    final sessions = change(await _read(key)).take(_limit);
    await _store.writeList(
        key, [for (final session in sessions) jsonEncode(session.toJson())]);
  }
}
