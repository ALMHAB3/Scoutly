import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../models/notification_item.dart';
import '../../../models/travel_package_model.dart';
import '../../home/data/home_repository.dart';
import '../data/notifications_store.dart';

/// The customer's notifications, the new ones apart from the read ones.
class NotificationsViewModel extends ViewModel {
  NotificationsViewModel({HomeRepository home = const HomeRepository()})
      : _home = home {
    follow(_notifications);
  }

  final _notifications = NotificationsStore.instance;
  final HomeRepository _home;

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

  /// A message that was tapped outside of the app and waits for its page.
  ValueNotifier<NotificationItem?> get tappedOnPhone =>
      PushNotificationService.instance.opened;

  /// Marks it as read, without waiting for the server, and answers the page
  /// it is about. Null when there is none.
  NotificationPage? open(NotificationItem item) {
    unawaited(_markRead(item.id));
    return item.page;
  }

  /// One that was tapped on the phone may not be in the list yet.
  Future<void> _markRead(String id) async {
    if (!_notifications.all.any((item) => item.id == id)) await refresh();
    await _notifications.markRead(id);
  }

  /// The offer of this notification is being read.
  bool isOpening(NotificationItem item) => item.id == _opening;
  String? _opening;

  /// The offer it is about. Null when it is gone or cannot be read.
  Future<TravelPackage?> offerOf(NotificationItem item) async {
    _opening = item.id;
    notifyListeners();
    final offers = (await _home.offers()).data ?? const [];
    _opening = null;
    notifyListeners();
    return offers.where((offer) => offer.id == item.offerId).firstOrNull;
  }
}
