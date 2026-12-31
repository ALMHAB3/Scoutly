import '../../../core/mvvm/view_model.dart';
import '../../../models/notification_item.dart';
import '../data/notifications_store.dart';

/// The customer's notifications, the new ones apart from the read ones.
class NotificationsViewModel extends ViewModel {
  NotificationsViewModel() {
    follow(_notifications);
  }

  final _notifications = NotificationsStore.instance;

  List<NotificationItem> get unread =>
      [..._notifications.all.where((item) => !item.isRead)];
  List<NotificationItem> get earlier =>
      [..._notifications.all.where((item) => item.isRead)];

  bool get isEmpty => _notifications.all.isEmpty;
  bool get hasUnread => _notifications.hasUnread;
  int get unreadCount => _notifications.unreadCount;

  Future<void> load() => _notifications.load();

  /// Reads the inbox again after a pull. False without an answer.
  Future<bool> refresh() => _notifications.refresh();

  Future<void> markAllRead() => _notifications.markAllRead();

  /// Marks it as read; true when it is about one of the customer's trips.
  Future<bool> open(NotificationItem item) async {
    await _notifications.markRead(item.id);
    return item.targetType == 'trip' || item.targetType == 'booking';
  }
}
