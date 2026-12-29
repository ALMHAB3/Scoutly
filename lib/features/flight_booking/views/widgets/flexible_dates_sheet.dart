import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/flexible_dates_view_model.dart';

/// Chooses months and the length of the trip; closes with the selection.
class FlexibleDatesSheet extends StatefulWidget {
  const FlexibleDatesSheet({super.key, required this.create});

  final FlexibleDatesViewModel Function() create;

  @override
  State<FlexibleDatesSheet> createState() => _FlexibleDatesSheetState();
}

class _FlexibleDatesSheetState extends State<FlexibleDatesSheet> {
  late final _viewModel = widget.create();
  late final _days = TextEditingController(text: _viewModel.otherDays);

  @override
  void dispose() {
    _days.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _sheet);

  Widget _sheet(BuildContext context, Widget? _) {
    final l10n = AppLocalizations.of(context);
    final selection = _viewModel.selection;
    final localizations = MaterialLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Text(
                l10n.flightSelectDates,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                l10n.flightTripLength,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _DurationChoice(
                    label: l10n.flightWeekend,
                    selected: _viewModel.isChosen(2),
                    onTap: () => _viewModel.chooseDays(2),
                  ),
                  _DurationChoice(
                    label: l10n.flightWeek,
                    selected: _viewModel.isChosen(7),
                    onTap: () => _viewModel.chooseDays(7),
                  ),
                  _DurationChoice(
                    label: l10n.flightMonth,
                    selected: _viewModel.isChosen(30),
                    onTap: () => _viewModel.chooseDays(30),
                  ),
                  _DurationChoice(
                    label: l10n.flightOther,
                    selected: _viewModel.isOther,
                    onTap: _viewModel.chooseOther,
                  ),
                ],
              ),
            ),
            if (_viewModel.isWeekend)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(
                  l10n.flightWeekendHint,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            if (_viewModel.isOther)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: TextField(
                  controller: _days,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.flightDuration,
                    suffixText: l10n.flightDays,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: _viewModel.typeDays,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
              child: Text(
                l10n.flightWhenToGo,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                l10n.flightSelectUpToMonths,
                style: TextStyle(
                  color: isDark ? AppColors.darkTextSecondary : context.uiMuted,
                  fontSize: 13,
                ),
              ),
            ),
            SizedBox(
              height: 128,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                itemCount: _viewModel.months.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final month = _viewModel.months[index];
                  final selected = _viewModel.isSelected(month);
                  return SizedBox(
                    width: 112,
                    child: Material(
                      color: selected
                          ? (isDark
                              ? AppColors.primary.withValues(alpha: 0.2)
                              : AppColors.primary.withValues(alpha: 0.08))
                          : (isDark
                              ? AppColors.darkSurface
                              : Theme.of(context).colorScheme.surface),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _viewModel.toggle(month),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : (isDark
                                      ? AppColors.darkBorder
                                      : context.uiBorder),
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : Icons.calendar_month_rounded,
                                color: selected
                                    ? context.uiPrimary
                                    : context.uiMuted,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                localizations.formatMonthYear(month),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: selected ? context.uiPrimary : null,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: AppButton(
                onPressed: selection == null
                    ? null
                    : () => Navigator.pop(context, selection),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: AppColors.primary,
                ),
                child: Text(l10n.flightSelectDates),
                expand: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DurationChoice extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DurationChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: AppColors.primary.withValues(alpha: 0.1),
        side: BorderSide(
          color: selected ? AppColors.primary : context.uiBorder,
        ),
        labelStyle: TextStyle(
          fontFamily: Theme.of(context).textTheme.labelLarge?.fontFamily,
          color: selected ? context.uiPrimary : null,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      );
}
