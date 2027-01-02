import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/mvvm/view_model_builder.dart';
import '../../../../global_widgets/while_open.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/notifications_view_model.dart';
import '../notifications_screen.dart';

/// Opens the notifications and counts the unread ones, on a dark background.
/// It asks for new ones while the app is open.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Material(
      color: AppColors.white.withAlpha(50),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const NotificationsScreen(),
            ),
          );
        },
        child: SizedBox(
          width: 48,
          height: 48,
          child: ViewModelBuilder(
            create: NotificationsViewModel.new,
            builder: (context, notifications) {
              final unread = notifications.unreadCount;
              return WhileOpen(
                every: const Duration(minutes: 1),
                call: notifications.refresh,
                child: Semantics(
                  button: true,
                  label: unread > 0
                      ? '${l10n.notificationsTitle}, ${l10n.notifUnreadCount(unread)}'
                      : l10n.notificationsTitle,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.notifications_none_rounded,
                          color: AppColors.white, size: 22),
                      if (unread > 0)
                        PositionedDirectional(
                          top: 2,
                          end: 2,
                          child: Container(
                            constraints: const BoxConstraints(
                              minWidth: 16,
                              minHeight: 16,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: const BoxDecoration(
                              color: AppColors.homeBadge,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              unread > 9 ? '9+' : '$unread',
                              style: const TextStyle(
                                color: AppColors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
