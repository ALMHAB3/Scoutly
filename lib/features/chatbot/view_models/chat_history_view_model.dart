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
    if (await refresh()) return;
    _sessions = [];
    notifyListeners();
  }

  /// Reads the talks again after a pull; the present ones stay when they
  /// cannot be read, and then it is false.
  Future<bool> refresh() async {
    try {
      _sessions = await _history.sessions();
    } catch (error) {
      debugPrint('The talks could not be read: ${error.runtimeType}');
      return false;
    }
    notifyListeners();
    return true;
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
