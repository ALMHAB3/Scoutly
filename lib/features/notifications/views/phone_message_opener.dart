import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/notification_item.dart';
import '../view_models/notifications_view_model.dart';
import 'open_notification.dart';

/// Opens the page of a message that is tapped on the phone. It is around the
/// customer's home, so a tap that starts the app waits for it.
class PhoneMessageOpener extends StatefulWidget {
  const PhoneMessageOpener({
    super.key,
    required this.child,
    this.create = NotificationsViewModel.new,
  });

  final Widget child;
  final NotificationsViewModel Function() create;

  @override
  State<PhoneMessageOpener> createState() => _PhoneMessageOpenerState();
}

class _PhoneMessageOpenerState extends State<PhoneMessageOpener> {
  late final NotificationsViewModel _notifications = widget.create();

  ValueNotifier<NotificationItem?> get _tapped => _notifications.tappedOnPhone;

  @override
  void initState() {
    super.initState();
    _tapped.addListener(_open);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  void _open() {
    final item = _tapped.value;
    if (item == null || !mounted) return;
    _tapped.value = null;
    unawaited(openNotification(Navigator.of(context), _notifications, item));
  }

  @override
  void dispose() {
    _tapped.removeListener(_open);
    _notifications.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
