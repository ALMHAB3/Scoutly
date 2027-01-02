import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/features/notifications/view_models/notifications_view_model.dart';
import 'package:scoutly/models/notification_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../home/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = NotificationsStore.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Session.instance.user = null;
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

  test('each notification leads to the page it is about', () async {
    final notifications = open();
    for (final (target, page) in [
      ('trip', NotificationPage.trips),
      ('booking', NotificationPage.trips),
      ('trip_request', NotificationPage.tripRequests),
      ('passport', NotificationPage.passport),
      ('visa', NotificationPage.visa),
      ('offer', NotificationPage.offer),
      ('of a later version', null),
      (null, null),
    ]) {
      final item = NotificationItem(
        id: '$target',
        kind: NotifKind.booking,
        title: 'x',
        subtitle: '',
        createdAt: DateTime(2026),
        targetType: target,
      );
      expect(notifications.open(item), page, reason: '$target');
    }
    await add('a');
    notifications.open(notifications.unread.single);
    await pumpEventQueue();
    expect(notifications.hasUnread, isFalse);
  });

  test('the offer of a notification is found unless it is gone', () async {
    final home = FakeHomeRepository()
      ..storedOffers = ApiResult.success([offer('a'), offer('b')]);
    final notifications = NotificationsViewModel(home: home);
    addTearDown(notifications.dispose);
    NotificationItem about(String id) => NotificationItem.fromServerJson(
        {'id': 1, 'target_type': 'offer', 'offer_id': id});
    final looking = notifications.offerOf(about('b'));
    expect(notifications.isOpening(about('b')), isTrue);
    expect((await looking)?.id, 'b');
    expect(notifications.isOpening(about('b')), isFalse);
    expect(await notifications.offerOf(about('c')), isNull);
    home.storedOffers = ApiResult.failure('offline');
    expect(await notifications.offerOf(about('b')), isNull);
  });
}
