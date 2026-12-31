import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/chatbot/view_models/chat_history_view_model.dart';
import 'package:scoutly/models/chat.dart';

import 'fakes.dart';

ChatSession _session(String id) =>
    ChatSession(id: id, title: id, savedAt: DateTime(2026), messages: const []);

void main() {
  test('reads the talks of this device', () async {
    final model = ChatHistoryViewModel(
        history: FakeChatHistoryStore([_session('1'), _session('2')]));
    addTearDown(model.dispose);
    expect(model.isLoading, isTrue);
    await model.load();
    expect(model.isLoading, isFalse);
    expect(model.sessions, hasLength(2));
  });

  test('a deleted talk leaves the page at once', () async {
    final store = FakeChatHistoryStore([_session('1'), _session('2')]);
    final model = ChatHistoryViewModel(history: store);
    addTearDown(model.dispose);
    await model.load();
    final deleted = model.delete(model.sessions.first);
    expect([for (final s in model.sessions) s.id], ['2']);
    await deleted;
    expect([for (final s in store.saved) s.id], ['2']);
  });

  test('talks that cannot be read end the waiting', () async {
    final model =
        ChatHistoryViewModel(history: FakeChatHistoryStore()..isBroken = true);
    addTearDown(model.dispose);
    await model.load();
    expect(model.isLoading, isFalse);
    expect(model.sessions, isEmpty);
  });

  test('a pull reads the talks again, and keeps them when it cannot', () async {
    final store = FakeChatHistoryStore([_session('1')]);
    final model = ChatHistoryViewModel(history: store);
    addTearDown(model.dispose);
    await model.load();
    await store.save(_session('2'));
    expect(await model.refresh(), isTrue);
    expect(model.sessions, hasLength(2));
    store.isBroken = true;
    expect(await model.refresh(), isFalse);
    expect(model.sessions, hasLength(2));
  });
}
