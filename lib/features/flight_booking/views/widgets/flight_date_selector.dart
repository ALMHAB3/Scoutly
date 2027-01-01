import 'dart:math' show max, min;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import 'flight_day_picker.dart';

/// The days to leave on, a calendar for them, and the way back of a round
/// trip.
class FlightDateSelector extends StatelessWidget {
  final DateTime departureDate;

  /// Null one way.
  final DateTime? returnDate;

  /// No day after it is offered. Null for all days.
  final DateTime? lastDay;
  final ValueChanged<DateTime> onSelected;
  final ValueChanged<DateTime> onReturnSelected;

  const FlightDateSelector({
    super.key,
    required this.departureDate,
    this.returnDate,
    this.lastDay,
    required this.onSelected,
    required this.onReturnSelected,
  });

  Future<void> _pickDeparture(BuildContext context) async {
    final day =
        await pickFlightDay(context, initial: departureDate, last: lastDay);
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
          _DayStrip(
            chosen: DateUtils.dateOnly(departureDate),
            last: DateUtils.dateOnly(lastDay ?? lastFlightDay()),
            onSelected: onSelected,
          ),
          if (back != null)
            _ReturnDay(day: back, onTap: () => _pickReturn(context, back)),
        ],
      ),
    );
  }
}

/// The days from today to [last], a week at a time. It starts around the
/// chosen one and follows it.
class _DayStrip extends StatefulWidget {
  const _DayStrip(
      {required this.chosen, required this.last, required this.onSelected});

  final DateTime chosen;
  final DateTime last;
  final ValueChanged<DateTime> onSelected;

  @override
  State<_DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<_DayStrip> {
  static const _inView = 7;

  late final _days =
      PageController(viewportFraction: 1 / _inView, initialPage: _firstInView);

  DateTime get _today => DateUtils.dateOnly(DateTime.now());

  /// Today, unless the search was made for a day that is over.
  DateTime get _first =>
      widget.chosen.isBefore(_today) ? widget.chosen : _today;

  int _daysTo(DateTime day) => DateTime.utc(day.year, day.month, day.day)
      .difference(DateTime.utc(_first.year, _first.month, _first.day))
      .inDays;

  /// Today and the chosen day are there, even when [_DayStrip.last] is over.
  int get _count =>
      1 + [widget.last, widget.chosen, _today].map(_daysTo).reduce(max);

  /// The chosen day has as many days before it as after it.
  int get _firstInView =>
      max(0, min(_daysTo(widget.chosen) - _inView ~/ 2, _count - _inView));

  @override
  void didUpdateWidget(_DayStrip old) {
    super.didUpdateWidget(old);
    if (old.chosen == widget.chosen && old.last == widget.last) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_days.hasClients) return;
      _days.animateToPage(_firstInView,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    });
  }

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final first = _first;
    return SizedBox(
      height: 78,
      child: PageView.builder(
        controller: _days,
        pageSnapping: false,
        padEnds: false,
        itemCount: _count,
        itemBuilder: (context, index) {
          final date = DateTime(first.year, first.month, first.day + index);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.5),
            child: _FlightDateCard(
              key: ValueKey(
                  'flight-date-${date.year}-${date.month}-${date.day}'),
              date: date,
              selected: date == widget.chosen,
              onTap: () => widget.onSelected(date),
            ),
          );
        },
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
  final bool selected;
  final VoidCallback onTap;

  const _FlightDateCard({
    super.key,
    required this.date,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final materialL10n = MaterialLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final theme = Theme.of(context);
    final background = theme.colorScheme.surface;
    Widget small(String text) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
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
        );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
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
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                small(DateFormat.E(locale).format(date)),
                Text(
                  materialL10n.formatDecimal(date.day),
                  style: TextStyle(
                    color: selected ? AppColors.white : context.uiInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                small(DateFormat.MMM(locale).format(date)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
