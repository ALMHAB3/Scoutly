import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/core/services/secure_local_store.dart';
import 'package:scoutly/features/chatbot/data/chat_history_store.dart';
import 'package:scoutly/models/chat.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

ChatSession _session(String id, [String text = 'Tripoli']) => ChatSession(
      id: id,
      title: text,
      savedAt: DateTime(2026),
      messages: [
        ChatMessage(text: text, isUser: true, timestamp: DateTime(2026)),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const store = ChatHistoryStore();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.instance.currentUser = null;
  });

  Future<List<String>> ids() async =>
      [for (final session in await store.sessions()) session.id];

  test('keeps the newest talk first and each talk once', () async {
    await store.save(_session('1'));
    await store.save(_session('2'));
    await store.save(_session('1', 'Benghazi'));
    expect(await ids(), ['1', '2']);
    expect((await store.sessions()).first.title, 'Benghazi');
    expect((await store.sessions()).first.messages.single.text, 'Benghazi');
  });

  test('keeps twenty talks', () async {
    for (var i = 1; i <= 22; i++) {
      await store.save(_session('$i'));
    }
    expect(await ids(), hasLength(20));
    expect(await ids(), isNot(contains('2')));
  });

  test('deletes one talk', () async {
    await store.save(_session('1'));
    await store.save(_session('2'));
    await store.delete('1');
    expect(await ids(), ['2']);
  });

  test('the talks of an account are its own', () async {
    await store.save(_session('1'));
    ApiService.instance.currentUser = UserModel.fromJson(
        const {'id': 1, 'name': 'A', 'email': 'a@example.com'});
    addTearDown(() => ApiService.instance.currentUser = null);
    expect(await ids(), isEmpty);
  });

  test('a talk that cannot be read does not hide the others', () async {
    await store.save(_session('1'));
    final key = ApiService.chatHistoryKey(null);
    final kept = await SecureLocalStore.instance.readList(key);
    await SecureLocalStore.instance.writeList(key, ['{broken', ...kept]);
    expect(await ids(), ['1']);
  });
}
