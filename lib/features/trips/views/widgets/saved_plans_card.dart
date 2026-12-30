import 'package:flutter/material.dart';

import '../../../../core/mvvm/view_model_builder.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/saved_plans_view_model.dart';
import '../saved_plans_screen.dart';

/// Opens the kept day plans; takes no room while there are none.
class SavedPlansCard extends StatelessWidget {
  const SavedPlansCard({super.key, this.create = SavedPlansViewModel.new});

  final SavedPlansViewModel Function() create;

  @override
  Widget build(BuildContext context) => ViewModelBuilder<SavedPlansViewModel>(
        create: create,
        builder: (context, viewModel) {
          final count = viewModel.plans.length;
          if (count == 0) return const SizedBox.shrink();
          return AppCard(
            key: const ValueKey('saved-plans-card'),
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () => SavedPlansScreen.open(context),
            child: Row(
              children: [
                Icon(Icons.bookmarks_rounded, color: context.uiPrimary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                      '${AppLocalizations.of(context).savedPlansTitle} ($count)',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                Icon(Icons.chevron_right_rounded, color: context.uiMuted),
              ],
            ),
          );
        },
      );
}
