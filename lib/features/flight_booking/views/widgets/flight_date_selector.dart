import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// A week of days to fly on, and a calendar for the others.
class FlightDateSelector extends StatelessWidget {
  final DateTime departureDate;
  final DateTime? selectedDate;
  final DateTime? lastDate;
  final ValueChanged<DateTime> onSelected;

  const FlightDateSelector({
    super.key,
    required this.departureDate,
    this.selectedDate,
    this.lastDate,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firstDate = DateTime(
      departureDate.year,
      departureDate.month,
      departureDate.day,
    );
    final today = DateUtils.dateOnly(DateTime.now());
    final endDate =
        DateTime(firstDate.year + 1, firstDate.month, firstDate.day);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.flightDateLabel,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              AppButton(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: selectedDate ?? departureDate,
                    firstDate: firstDate.isBefore(today) ? firstDate : today,
                    lastDate: endDate,
                  );
                  if (picked != null &&
                      (lastDate == null || !picked.isAfter(lastDate!))) {
                    onSelected(picked);
                  }
                },
                style: TextButton.styleFrom(
                  foregroundColor: context.uiPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: Text(l10n.flightCalendar),
                variant: AppButtonVariant.text,
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 62,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 350;
                return Row(
                  children: List.generate(7, (index) {
                    final date = firstDate.add(Duration(days: index));
                    final isAfterReturn = lastDate != null &&
                        DateUtils.dateOnly(date)
                            .isAfter(DateUtils.dateOnly(lastDate!));
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(
                          end: index == 6 ? 0 : 5,
                        ),
                        child: _FlightDateCard(
                          key: ValueKey(
                            'flight-date-${date.year}-${date.month}-${date.day}',
                          ),
                          date: date,
                          compact: compact,
                          selected: DateUtils.isSameDay(
                            date,
                            selectedDate ?? departureDate,
                          ),
                          enabled: !isAfterReturn,
                          onTap: () => onSelected(date),
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FlightDateCard extends StatelessWidget {
  final DateTime date;
  final bool compact;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _FlightDateCard({
    super.key,
    required this.date,
    required this.compact,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final materialL10n = MaterialLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final weekday = compact
        ? materialL10n.narrowWeekdays[date.weekday % 7]
        : DateFormat.E(locale).format(date);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final background = theme.colorScheme.surface;
    return SizedBox(
      child: Material(
        color: selected ? AppColors.primary : background,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: !enabled
                    ? (isDark ? AppColors.darkBorder : context.uiBorder)
                    : selected
                        ? AppColors.primaryLight
                        : isDark
                            ? AppColors.darkBorder
                            : context.uiBorder,
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  weekday,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: selected
                        ? AppColors.white.withValues(alpha: 0.76)
                        : isDark
                            ? AppColors.darkTextSecondary
                            : context.uiMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  materialL10n.formatDecimal(date.day),
                  style: TextStyle(
                    color: selected
                        ? AppColors.white
                        : !enabled
                            ? context.uiMuted
                            : isDark
                                ? AppColors.darkTextPrimary
                                : context.uiInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
