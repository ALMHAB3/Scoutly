import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/saved_plan.dart';
import '../../chatbot/views/widgets/itinerary_plan_card.dart';
import '../view_models/saved_plans_view_model.dart';

/// The day plans the customer kept.
class SavedPlansScreen extends StatelessWidget {
  const SavedPlansScreen({
    super.key,
    this.showTiles = true,
    this.create = SavedPlansViewModel.new,
  });

  /// Tests turn the map tiles off.
  final bool showTiles;
  final SavedPlansViewModel Function() create;

  static Future<void> open(BuildContext context) => Navigator.push(context,
      MaterialPageRoute<void>(builder: (_) => const SavedPlansScreen()));

  Future<void> _delete(BuildContext context, SavedPlansViewModel viewModel,
      SavedPlan saved) async {
    final l10n = AppLocalizations.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.savedPlanDeleteTitle),
        content: Text(l10n.savedPlanDeleteBody),
        actions: [
          AppButton(
            onPressed: () => Navigator.pop(context, false),
            variant: AppButtonVariant.text,
            child: Text(l10n.cancel),
          ),
          AppButton(
            key: const ValueKey('saved-plan-delete-confirm'),
            onPressed: () => Navigator.pop(context, true),
            variant: AppButtonVariant.text,
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (sure == true) await viewModel.remove(saved);
  }

  void _show(BuildContext context, SavedPlan saved) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            appBar:
                AppBar(title: Text(AppLocalizations.of(context).planTripTitle)),
            body: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              child: ItineraryPlanCard(plan: saved.plan, showTiles: showTiles),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.savedPlansTitle)),
      body: ViewModelBuilder<SavedPlansViewModel>(
        create: create,
        builder: (context, viewModel) => ScoutlyRefreshIndicator(
          onRefresh: viewModel.refresh,
          child: viewModel.plans.isEmpty
              ? PullableState(
                  child: AppEmptyState(
                  icon: Icons.bookmarks_outlined,
                  title: l10n.savedPlansEmpty,
                  body: l10n.savedPlansEmptyHint,
                ))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  children: [
                    for (final saved in viewModel.plans)
                      _SavedPlanTile(
                        saved: saved,
                        onOpen: () => _show(context, saved),
                        onDelete: () => _delete(context, viewModel, saved),
                      ),
                    Text(l10n.planTripDeviceOnly,
                        style: TextStyle(fontSize: 12, color: context.uiMuted)),
                  ],
                ),
        ),
      ),
    );
  }
}

class _SavedPlanTile extends StatelessWidget {
  const _SavedPlanTile({
    required this.saved,
    required this.onOpen,
    required this.onDelete,
  });

  final SavedPlan saved;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final plan = saved.plan;
    final date = plan.days.first.date;
    final muted = TextStyle(fontSize: 12, color: context.uiMuted);
    return AppCard(
      key: ValueKey('saved-plan-${saved.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 4, 8),
      onTap: onOpen,
      child: Row(
        children: [
          Icon(Icons.map_rounded, color: context.uiPrimary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.chatItineraryTitle(plan.city(language)),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                    l10n.planSummary(
                        plan.days.length, plan.stopCount, plan.travelMinutes),
                    style: muted),
                if (date != null)
                  Text(DateFormat.yMMMEd(language).format(date), style: muted),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.delete,
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline_rounded, color: context.uiMuted),
          ),
        ],
      ),
    );
  }
}
