import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/notification_setting.dart';
import '../view_models/notification_settings_view_model.dart';

class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen(
      {super.key, this.create = NotificationSettingsViewModel.new});

  final NotificationSettingsViewModel Function() create;

  @override
  Widget build(BuildContext context) => ViewModelBuilder(
        create: () => create()..load(),
        builder: _page,
      );

  Widget _page(BuildContext context, NotificationSettingsViewModel settings) {
    final l10n = AppLocalizations.of(context);
    final items = [
      (
        Icons.flight_rounded,
        AppColors.primary,
        l10n.tripReminders,
        l10n.tripRemindersDesc,
        NotificationSetting.trips,
      ),
      (
        Icons.local_offer_rounded,
        AppColors.accentOrange,
        l10n.promotions,
        l10n.promotionsDesc,
        NotificationSetting.promotions,
      ),
      (
        Icons.auto_awesome_rounded,
        AppColors.accentPurple,
        l10n.zenMessages,
        l10n.zenMessagesDesc,
        NotificationSetting.assistant,
      ),
      (
        Icons.info_outline_rounded,
        AppColors.accentTeal,
        l10n.generalUpdates,
        l10n.generalUpdatesDesc,
        NotificationSetting.general,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.notificationSettingsTitle)),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final (icon, color, title, subtitle, setting) = items[i];
          return AppCard(
            padding: const EdgeInsets.all(16),
            shadow: false,
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: context.uiAccent(color), size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14)),
                      Text(subtitle,
                          style:
                              TextStyle(color: context.uiMuted, fontSize: 12)),
                    ],
                  ),
                ),
                Switch(
                  value: settings.isOn(setting),
                  activeThumbColor: context.uiAccent(color),
                  onChanged: (on) => settings.turn(setting, on),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
