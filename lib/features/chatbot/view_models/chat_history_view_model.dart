import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../models/chat.dart';
import '../data/chat_history_store.dart';

/// The talks kept on this device.
class ChatHistoryViewModel extends ViewModel {
  ChatHistoryViewModel({ChatHistoryStore history = const ChatHistoryStore()})
      : _history = history;

  final ChatHistoryStore _history;

  List<ChatSession> get sessions => _sessions ?? const [];
  List<ChatSession>? _sessions;

  bool get isLoading => _sessions == null;

  Future<void> load() async {
    try {
      _sessions = await _history.sessions();
    } catch (error) {
      debugPrint('The talks could not be read: ${error.runtimeType}');
      _sessions = [];
    }
    notifyListeners();
  }

  Future<void> delete(ChatSession session) async {
    _sessions = [
      for (final other in sessions)
        if (other.id != session.id) other,
    ];
    notifyListeners();
    await _history.delete(session.id);
  }
}
