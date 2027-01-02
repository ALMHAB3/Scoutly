import 'package:flutter/material.dart';

import '../../../global_widgets/app_shell.dart';
import '../../../models/notification_item.dart';
import '../../../routes/app_routes.dart';
import '../../home/view_models/offers_view_model.dart';
import '../../requests/views/my_trip_requests_screen.dart';
import '../../requests/views/passport_screen.dart';
import '../view_models/notifications_view_model.dart';

/// Opens the page [item] is about, above the present one.
Future<void> openNotification(NavigatorState navigator,
    NotificationsViewModel notifications, NotificationItem item) async {
  if (notifications.isOpening(item)) return;
  switch (notifications.open(item)) {
    case NotificationPage.trips:
      AppDockBar.leaveWith(navigator, 3);
    case NotificationPage.tripRequests:
      await navigator.push<void>(
          MaterialPageRoute(builder: (_) => const MyTripRequestsScreen()));
    case NotificationPage.passport:
      await navigator.push<void>(
          MaterialPageRoute(builder: (_) => const PassportScreen()));
    case NotificationPage.visa:
      await navigator.pushNamed(AppRoutes.visa);
    case NotificationPage.offer:
      final offer = await notifications.offerOf(item);
      if (!navigator.mounted) return;
      await (offer == null
          ? navigator.pushNamed(AppRoutes.packagesList,
              arguments: const PackagesListArgs(kind: PackagesListKind.deals))
          : navigator.pushNamed(AppRoutes.packageDetail, arguments: offer));
    case null:
      return;
  }
}
