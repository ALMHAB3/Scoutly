import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../models/notification_item.dart';
import '../../../models/travel_package_model.dart';
import '../../../models/trip_model.dart';

/// The account's notifications: the server's inbox, and what happened on
/// this device (a booking, a cancelled trip), which is kept on the device.
class NotificationsStore extends ChangeNotifier {
  static final NotificationsStore instance = NotificationsStore._();
  NotificationsStore._();

  static ApiClient get _api => ApiClient.instance;

  static const int _maxStored = 30;
  final List<NotificationItem> _items = [];

  List<NotificationItem> get all => List.unmodifiable(_items);
  bool get hasUnread => _items.any((n) => !n.isRead);
  int get unreadCount =>
      _items.where((notification) => !notification.isRead).length;

  String get _key => 'notifications_${Session.instance.user?.email ?? 'guest'}';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];
    _items
      ..clear()
      ..addAll(raw.map((entry) {
        try {
          return NotificationItem.fromJson(
              jsonDecode(entry) as Map<String, dynamic>);
        } catch (error) {
          debugPrint('Ignoring invalid saved notification: $error');
          return null;
        }
      }).whereType<NotificationItem>());
    _sortNewestFirst();
    notifyListeners();
    await refresh();
  }

  /// Reads the server's inbox again, also after a pull; the present one stays
  /// without an answer. False when there was none.
  Future<bool> refresh() async {
    // The server inbox belongs to customers; admins and partners have none.
    if (!Session.instance.savesOnServer) return true;
    final keyAtLoad = _key;
    final result = await _api.list(
        '/notifications', 'notifications', (row) => row,
        query: {'limit': 50});
    if (_key != keyAtLoad) return true;
    if (!result.isSuccess || result.data == null) return false;
    final localItems =
        _items.where((notification) => notification.serverId == null).toList();
    final serverBookingRefs = result.data!
        .map((row) => row['booking_ref']?.toString())
        .whereType<String>()
        .where((reference) => reference.isNotEmpty)
        .toSet();
    localItems.removeWhere((notification) =>
        notification.bookingRef != null &&
        serverBookingRefs.contains(notification.bookingRef));
    _items
      ..clear()
      ..addAll(result.data!.map(NotificationItem.fromServerJson))
      ..addAll(localItems);
    _sortNewestFirst();
    notifyListeners();
    await _persist();
    return true;
  }

  /// Forgets the list in memory when the account signs out.
  void clear() {
    _items.clear();
    notifyListeners();
  }

  Future<void> add({
    required NotifKind kind,
    required String title,
    required String subtitle,
    String? dedupeId,
    String? bookingRef,
  }) async {
    if (dedupeId != null && _items.any((n) => n.id == dedupeId)) return;
    _items.insert(
        0,
        NotificationItem(
          id: dedupeId ?? DateTime.now().millisecondsSinceEpoch.toString(),
          kind: kind,
          title: title,
          subtitle: subtitle,
          createdAt: DateTime.now(),
          bookingRef: bookingRef,
        ));
    if (_items.length > _maxStored)
      _items.removeRange(_maxStored, _items.length);
    notifyListeners();
    await _persist();
  }

  Future<void> refreshAfterBooking({
    required String title,
    required String subtitle,
    required String bookingRef,
  }) async {
    final normalizedReference = bookingRef.trim();
    await load();
    if (_items.any((notification) =>
        notification.serverId != null &&
        notification.bookingRef == normalizedReference)) {
      return;
    }
    await add(
      kind: NotifKind.booking,
      title: title,
      subtitle: subtitle,
      bookingRef: normalizedReference,
      dedupeId: 'local-booking-$normalizedReference',
    );
  }

  /// Tells about offers this account has not seen yet. The first time, all
  /// offers count as seen, so nobody starts with a pile of notifications.
  Future<void> notifyNewOffers(List<TravelPackage> offers,
      {required String promoTitle}) async {
    final seenKey = '${_key}_seen_offers';
    final prefs = await SharedPreferences.getInstance();
    final seen = (prefs.getStringList(seenKey) ?? []).toSet();
    final isFirstRun = seen.isEmpty;
    var changed = false;
    for (final o in offers) {
      if (seen.add(o.id)) {
        changed = true;
        if (!isFirstRun) {
          await add(
              kind: NotifKind.promo,
              title: promoTitle,
              subtitle: o.title,
              dedupeId: 'offer_${o.id}');
        }
      }
    }
    if (changed) await prefs.setStringList(seenKey, seen.toList());
  }

  /// Reminds once of each trip that leaves within three days.
  Future<void> checkTripReminders(List<TripModel> trips,
      {required String reminderTitle}) async {
    final now = DateTime.now();
    for (final t in trips) {
      if (t.status != 'upcoming') continue;
      final daysUntil = t.departureDate.difference(now).inDays;
      if (daysUntil < 0 || daysUntil > 3) continue;
      await add(
        kind: NotifKind.reminder,
        title: reminderTitle,
        subtitle: '${t.originCode} → ${t.destinationCode}',
        dedupeId: 'reminder_${t.id}',
      );
    }
  }

  Future<void> markRead(String id) async {
    final index = _items.indexWhere((notification) => notification.id == id);
    if (index < 0 || _items[index].isRead) return;
    final notification = _items[index];
    if (notification.serverId != null) {
      final result = await _api.send(
          (http) => http.put('/notifications/${notification.serverId}/read'));
      if (!result.isSuccess) return;
    }
    // The list can change while the server answers.
    final current = _items.indexWhere((item) => item.id == id);
    if (current < 0) return;
    _items[current] = _items[current].copyWith(isRead: true);
    notifyListeners();
    await _persist();
  }

  Future<void> markAllRead() async {
    if (!hasUnread) return;
    final unreadServerItems =
        _items.where((item) => !item.isRead && item.serverId != null);
    var serverMarked = unreadServerItems.isEmpty;
    if (!serverMarked && Session.instance.user != null) {
      serverMarked =
          (await _api.send((http) => http.put('/notifications/read-all')))
              .isSuccess;
    }
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].serverId == null || serverMarked) {
        _items[i] = _items[i].copyWith(isRead: true);
      }
    }
    notifyListeners();
    await _persist();
  }

  void _sortNewestFirst() {
    _items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final localItems =
        _items.where((notification) => notification.serverId == null);
    await prefs.setStringList(
      _key,
      localItems
          .map((notification) => jsonEncode(notification.toJson()))
          .toList(),
    );
  }
}
