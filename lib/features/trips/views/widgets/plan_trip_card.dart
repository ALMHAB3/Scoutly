import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../routes/app_routes.dart';

/// Opens the day planner. Shown on Home and in My Trips.
class PlanTripCard extends StatelessWidget {
  const PlanTripCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      key: const ValueKey('plan-trip-card'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => Navigator.pushNamed(context, AppRoutes.planTrip),
      child: Row(
        children: [
          Icon(Icons.edit_calendar_rounded, color: context.uiPrimary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.planTripTitle,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(l10n.planTripSubtitle,
                    style: TextStyle(fontSize: 12, color: context.uiMuted)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: context.uiMuted),
        ],
      ),
    );
  }
}
