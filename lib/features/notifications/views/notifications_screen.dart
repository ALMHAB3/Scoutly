import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/app_shell.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/notification_item.dart';
import '../view_models/notifications_view_model.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({
    super.key,
    this.create = NotificationsViewModel.new,
  });

  final NotificationsViewModel Function() create;

  @override
  Widget build(BuildContext context) => ViewModelBuilder(
        create: () => create()..load(),
        builder: _page,
      );

  Widget _page(BuildContext context, NotificationsViewModel notifications) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final NotificationsViewModel(:unread, :earlier) = notifications;
    final rows = [
      if (unread.isNotEmpty) _NotificationRow.section(l10n.notifNewSection),
      ...unread.map(_NotificationRow.notification),
      if (earlier.isNotEmpty)
        _NotificationRow.section(l10n.notifEarlierSection),
      ...earlier.map(_NotificationRow.notification),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.notificationsTitle),
        actions: [
          if (notifications.hasUnread)
            AppButton(
              onPressed: notifications.markAllRead,
              child: Text(l10n.notifMarkAllRead),
              variant: AppButtonVariant.text,
            ),
        ],
      ),
      body: notifications.isEmpty
          ? AppEmptyState(
              icon: Icons.notifications_none_rounded,
              title: l10n.notifEmptyTitle,
              body: l10n.notifEmptyHint,
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                if (row.sectionTitle != null) {
                  return Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 14, 4, 8),
                    child: Text(
                      row.sectionTitle!,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : context.uiMuted,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  );
                }
                return _NotificationCard(
                  notification: row.notification!,
                  onTap: () => _open(context, notifications, row.notification!),
                );
              },
            ),
    );
  }

  Future<void> _open(BuildContext context, NotificationsViewModel notifications,
      NotificationItem item) async {
    final showTrips = await notifications.open(item);
    if (!showTrips || !context.mounted) return;
    Navigator.of(context).pop();
    AppShellTabController.goToTab(3);
  }
}

class _NotificationRow {
  final String? sectionTitle;
  final NotificationItem? notification;

  const _NotificationRow.section(this.sectionTitle) : notification = null;
  const _NotificationRow.notification(this.notification) : sectionTitle = null;
}

class _NotificationCard extends StatelessWidget {
  final NotificationItem notification;
  final VoidCallback onTap;

  const _NotificationCard({
    required this.notification,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = context.uiAccent(_iconColor(notification.kind));

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: notification.isRead
            ? (isDark ? AppColors.darkSurface : context.uiSurface)
            : (isDark ? AppColors.darkSurfaceSecondary : context.uiTint),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 12, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : context.uiBorder,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(_iconFor(notification.kind),
                      color: iconColor, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notification.localizedTitle(locale.languageCode),
                        style: TextStyle(
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : context.uiInk,
                          fontWeight: notification.isRead
                              ? FontWeight.w600
                              : FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        notification.localizedSubtitle(locale.languageCode),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : context.uiMuted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _timeLabel(context, notification.createdAt, l10n),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : context.uiMuted,
                            ),
                      ),
                    ],
                  ),
                ),
                if (!notification.isRead) ...[
                  const SizedBox(width: 8),
                  Icon(
                    Icons.circle,
                    size: 9,
                    color: context.uiPrimary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(NotifKind kind) => switch (kind) {
        NotifKind.booking => Icons.confirmation_num_outlined,
        NotifKind.cancel => Icons.event_busy_outlined,
        NotifKind.chat => Icons.auto_awesome_outlined,
        NotifKind.promo => Icons.local_offer_outlined,
        NotifKind.reminder => Icons.schedule_rounded,
      };

  static Color _iconColor(NotifKind kind) => switch (kind) {
        NotifKind.booking => AppColors.primary,
        NotifKind.cancel => AppColors.accentRed,
        NotifKind.chat => AppColors.accentPurple,
        NotifKind.promo => AppColors.accentOrange,
        NotifKind.reminder => AppColors.accentTeal,
      };

  static String _timeLabel(
    BuildContext context,
    DateTime createdAt,
    AppLocalizations l10n,
  ) {
    final elapsed = DateTime.now().difference(createdAt.toLocal());
    if (elapsed.inMinutes < 1) return l10n.notifTimeAgoNow;
    if (elapsed.inHours < 1) return l10n.notifTimeAgoMinutes(elapsed.inMinutes);
    if (elapsed.inHours < 24) return l10n.notifTimeAgoHours(elapsed.inHours);
    if (elapsed.inDays < 7) return l10n.notifTimeAgoDays(elapsed.inDays);
    return MaterialLocalizations.of(context)
        .formatMediumDate(createdAt.toLocal());
  }
}
