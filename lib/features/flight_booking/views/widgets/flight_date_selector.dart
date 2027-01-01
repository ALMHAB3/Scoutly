import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import 'flight_day_picker.dart';

/// The days around the chosen one, a calendar for the others, and the way
/// back of a round trip.
class FlightDateSelector extends StatelessWidget {
  final DateTime departureDate;

  /// Null one way.
  final DateTime? returnDate;
  final ValueChanged<DateTime> onSelected;
  final ValueChanged<DateTime> onReturnSelected;

  const FlightDateSelector({
    super.key,
    required this.departureDate,
    this.returnDate,
    required this.onSelected,
    required this.onReturnSelected,
  });

  static const _daysBefore = 3;

  /// The chosen day has as many days before it as after it, from today on.
  DateTime get _firstShown {
    final chosen = DateUtils.dateOnly(departureDate);
    final today = DateUtils.dateOnly(DateTime.now());
    if (chosen.isBefore(today)) return chosen;
    final first =
        DateTime(chosen.year, chosen.month, chosen.day - _daysBefore);
    return first.isBefore(today) ? today : first;
  }

  Future<void> _pickDeparture(BuildContext context) async {
    final day = await pickFlightDay(context, initial: departureDate);
    if (day != null) onSelected(day);
  }

  Future<void> _pickReturn(BuildContext context, DateTime current) async {
    final day =
        await pickFlightDay(context, initial: current, first: departureDate);
    if (day != null) onReturnSelected(day);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final first = _firstShown;
    final back = returnDate;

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
                onPressed: () => _pickDeparture(context),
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
                    final date =
                        DateTime(first.year, first.month, first.day + index);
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
                          selected: DateUtils.isSameDay(date, departureDate),
                          onTap: () => onSelected(date),
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
          if (back != null)
            _ReturnDay(day: back, onTap: () => _pickReturn(context, back)),
        ],
      ),
    );
  }
}

/// When the traveler comes back; opens the calendar.
class _ReturnDay extends StatelessWidget {
  const _ReturnDay({required this.day, required this.onTap});

  final DateTime day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final date = MaterialLocalizations.of(context).formatMediumDate(day);
    return Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('flight-return-date'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(Icons.flight_land_rounded,
                  color: context.uiPrimary, size: 18),
              const SizedBox(width: 8),
              Text(l10n.returnDate, style: TextStyle(color: context.uiMuted)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  date,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: context.uiInk, fontWeight: FontWeight.w800),
                ),
              ),
              Icon(Icons.edit_calendar_outlined,
                  color: context.uiPrimary, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlightDateCard extends StatelessWidget {
  final DateTime date;
  final bool compact;
  final bool selected;
  final VoidCallback onTap;

  const _FlightDateCard({
    super.key,
    required this.date,
    required this.compact,
    required this.selected,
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
    final background = theme.colorScheme.surface;
    return SizedBox(
      child: Material(
        color: selected ? AppColors.primary : background,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: selected ? AppColors.primaryLight : context.uiBorder,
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
                        : context.uiMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  materialL10n.formatDecimal(date.day),
                  style: TextStyle(
                    color: selected ? AppColors.white : context.uiInk,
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
