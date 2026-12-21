import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/secure_local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('moves a plain profile copy into the secure store', () async {
    SharedPreferences.setMockInitialValues({'local_current_user': '{"id":1}'});
    final store = SecureLocalStore();

    expect(await store.read('local_current_user'), '{"id":1}');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('local_current_user'), isFalse);
    expect(await const FlutterSecureStorage().read(key: 'local_current_user'),
        '{"id":1}');
  });

  test('moves a plain chat history list and keeps its order', () async {
    SharedPreferences.setMockInitialValues({
      'zen_chat_history_a@b.c': ['{"id":"2"}', '{"id":"1"}'],
    });
    final store = SecureLocalStore();

    expect(await store.readList('zen_chat_history_a@b.c'),
        ['{"id":"2"}', '{"id":"1"}']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('zen_chat_history_a@b.c'), isFalse);
  });

  test('delete removes both copies', () async {
    SharedPreferences.setMockInitialValues({'k': 'plain'});
    final store = SecureLocalStore();
    await store.write('k', 'secret');
    await store.delete('k');
    expect(await store.read('k'), isNull);
  });
}
