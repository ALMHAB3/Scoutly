import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flexible_flight_selection.dart';
import '../../view_models/flexible_dates_view_model.dart';
import 'flexible_dates_sheet.dart';

/// Opens the choice of flexible months and shows what was chosen.
class FlexibleFlightDatesButton extends StatelessWidget {
  final FlexibleFlightSelection? selection;
  final ValueChanged<FlexibleFlightSelection> onChanged;

  const FlexibleFlightDatesButton({
    super.key,
    required this.selection,
    required this.onChanged,
  });

  Future<void> _openSheet(BuildContext context) async {
    final selected = await showModalBottomSheet<FlexibleFlightSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => FlexibleDatesSheet(
          create: () => FlexibleDatesViewModel(initial: selection)),
    );
    if (selected != null) onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final months = selection?.departureMonths
            .map((month) => MaterialLocalizations.of(context)
                .formatMonthYear(DateTime(month.year, month.month, 1)))
            .toList() ??
        const <String>[];
    final label = selection == null
        ? l10n.flightFlexibleButton
        : '${months.join(', ')} · ${selection!.tripDurationDays} ${l10n.flightDays}';

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: AppButton.icon(
        onPressed: () => _openSheet(context),
        icon: const Icon(Icons.date_range_rounded, size: 18),
        label: Text(
          label,
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        style: TextButton.styleFrom(
          foregroundColor: context.uiPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        variant: AppButtonVariant.text,
      ),
    );
  }
}
