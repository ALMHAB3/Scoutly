import 'package:flutter/material.dart';

import '../../../global_widgets/app_network_image.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/confirm_dialog.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/announcement_model.dart';
import '../view_models/announcement_view_models.dart';
import 'widgets/announcement_editor.dart';
import 'widgets/reloadable.dart';

/// Catalog tab where the admin writes the home screen's announcements.
class AdminAnnouncementsTab extends StatefulWidget {
  const AdminAnnouncementsTab({
    super.key,
    this.create = AdminAnnouncementsViewModel.new,
    this.createEditor = AnnouncementEditorViewModel.new,
  });

  final AdminAnnouncementsViewModel Function() create;
  final AnnouncementEditorViewModel Function({Announcement item}) createEditor;

  @override
  State<AdminAnnouncementsTab> createState() => _AdminAnnouncementsTabState();
}

class _AdminAnnouncementsTabState extends State<AdminAnnouncementsTab>
    with Reloadable<AdminAnnouncementsTab> {
  late final _announcements = widget.create();

  @override
  void initState() {
    super.initState();
    _announcements.reload();
  }

  @override
  void dispose() {
    _announcements.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() => _announcements.reload();

  Future<void> _edit([Announcement item = const Announcement()]) async {
    final saved = await showAnnouncementEditor(
        context, () => widget.createEditor(item: item));
    if (saved && mounted) await reload();
  }

  Future<void> _delete(Announcement item) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.announcementDeleteTitle,
      message: l10n.adminDeleteConfirmation,
      confirmLabel: l10n.adminDelete,
      isDanger: true,
    );
    if (!confirmed || !mounted) return;
    final result = await _announcements.delete(item.id);
    if (!mounted) return;
    if (result.isFailure) {
      AppSnackbar.error(context, result.errorMessage ?? l10n.genericError);
      return;
    }
    AppSnackbar.success(context, l10n.announcementDeleted);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _announcements,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_announcements.isReading) {
      return Center(child: CircularProgressIndicator(color: context.uiPrimary));
    }
    return ScoutlyRefreshIndicator(
      onRefresh: _announcements.refresh,
      child: _content(l10n),
    );
  }

  Widget _content(AppLocalizations l10n) {
    if (_announcements.error case final error?) {
      return PullableState(
        child: AppEmptyState(
          icon: Icons.error_outline_rounded,
          title: error,
          isError: true,
          actions: [
            AppButton(onPressed: reload, child: Text(l10n.adminRefresh)),
          ],
        ),
      );
    }
    final add = AppButton.icon(
      onPressed: () => _edit(),
      icon: const Icon(Icons.add_rounded),
      label: Text(l10n.announcementAdd),
      expand: false,
    );
    final items = _announcements.items ?? const [];
    if (items.isEmpty) {
      return PullableState(
        child: AppEmptyState(
          icon: Icons.campaign_outlined,
          title: l10n.announcementEmptyTitle,
          body: l10n.announcementEmptyBody,
          actions: [add],
        ),
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Align(alignment: AlignmentDirectional.centerEnd, child: add),
        const SizedBox(height: 16),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _AdminAnnouncementCard(
              item: item,
              pictureUrl: _announcements.pictureUrl(item.imageUrl),
              onEdit: () => _edit(item),
              onDelete: () => _delete(item),
            ),
          ),
      ],
    );
  }
}

class _AdminAnnouncementCard extends StatelessWidget {
  const _AdminAnnouncementCard({
    required this.item,
    required this.pictureUrl,
    required this.onEdit,
    required this.onDelete,
  });

  final Announcement item;
  final String pictureUrl;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final (icon, label, color) = switch (item.status) {
      'live' => (
          Icons.visibility_outlined,
          l10n.announcementStatusLive,
          context.uiSuccess
        ),
      'scheduled' => (
          Icons.schedule_rounded,
          l10n.announcementStatusScheduled,
          context.uiWarning
        ),
      'ended' => (
          Icons.event_busy_outlined,
          l10n.announcementStatusEnded,
          context.uiMuted
        ),
      _ => (
          Icons.visibility_off_outlined,
          l10n.announcementStatusHidden,
          context.uiMuted
        ),
    };
    final dates = [
      if (item.startsOn != null)
        '${l10n.announcementStartsOn}: ${announcementDay(context, item.startsOn!)}',
      if (item.endsOn != null)
        '${l10n.announcementEndsOn}: ${announcementDay(context, item.endsOn!)}',
    ].join('\n');
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AppNetworkImage(
                  url: pictureUrl,
                  fallbackIcon: Icons.campaign_outlined,
                  width: 72,
                  height: 72,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayTitle(language),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: context.uiInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(icon, size: 16, color: color),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (dates.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        dates,
                        style: TextStyle(fontSize: 13, color: context.uiMuted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              AppButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: Text(l10n.adminDelete),
                variant: AppButtonVariant.text,
              ),
              AppButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: Text(l10n.announcementEdit),
                variant: AppButtonVariant.secondary,
                expand: false,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
