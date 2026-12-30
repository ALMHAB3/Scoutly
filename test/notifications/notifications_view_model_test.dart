import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/features/notifications/view_models/notifications_view_model.dart';
import 'package:scoutly/models/notification_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = NotificationsStore.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.instance.currentUser = null;
    store.clear();
  });
  tearDown(store.clear);

  Future<void> add(String id) => store.add(
      kind: NotifKind.reminder, title: id, subtitle: '', dedupeId: id);

  NotificationsViewModel open() {
    final notifications = NotificationsViewModel();
    addTearDown(notifications.dispose);
    return notifications;
  }

  test('new notifications are kept apart from the read ones', () async {
    final notifications = open();
    expect(notifications.isEmpty, isTrue);
    expect(notifications.hasUnread, isFalse);
    await add('a');
    await add('b');
    await store.markRead('a');
    expect(notifications.isEmpty, isFalse);
    expect(notifications.unread.map((item) => item.id), ['b']);
    expect(notifications.earlier.map((item) => item.id), ['a']);
    expect(notifications.unreadCount, 1);
  });

  test('all of them are marked as read at once', () async {
    await add('a');
    await add('b');
    final notifications = open();
    await notifications.markAllRead();
    expect(notifications.hasUnread, isFalse);
    expect(notifications.earlier, hasLength(2));
  });

  test('what was saved on the device is read again', () async {
    await add('a');
    store.clear();
    final notifications = open();
    await notifications.load();
    expect(notifications.unread.single.id, 'a');
  });

  test('a notification about a booking leads to the trips', () async {
    final notifications = open();
    for (final (target, leads) in [
      ('trip', true),
      ('booking', true),
      ('visa', false),
      (null, false),
    ]) {
      final item = NotificationItem(
        id: '$target',
        kind: NotifKind.booking,
        title: 'x',
        subtitle: '',
        createdAt: DateTime(2026),
        targetType: target,
      );
      expect(await notifications.open(item), leads, reason: '$target');
    }
    await add('a');
    await notifications.open(notifications.unread.single);
    expect(notifications.hasUnread, isFalse);
  });
}
