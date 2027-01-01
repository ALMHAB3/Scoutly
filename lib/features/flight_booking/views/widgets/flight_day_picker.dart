import 'package:flutter/material.dart';

/// The last day a flight can be looked for: two years ahead.
DateTime lastFlightDay() {
  final today = DateTime.now();
  return DateTime(today.year + 2, today.month, today.day);
}

/// The calendar of a flight: from [first], or today, to [last], or the last
/// day there is.
///
/// It opens with [initial], or with the closest day that can be chosen: a
/// form may have been open since yesterday.
Future<DateTime?> pickFlightDay(BuildContext context,
    {required DateTime initial, DateTime? first, DateTime? last}) {
  DateTime within(DateTime day, DateTime from, DateTime to) =>
      day.isBefore(from)
          ? from
          : day.isAfter(to)
              ? to
              : day;
  final today = DateUtils.dateOnly(DateTime.now());
  final farthest = lastFlightDay();
  final from = within(first ?? today, today, farthest);
  final to = within(last ?? farthest, from, farthest);
  return showDatePicker(
    context: context,
    initialDate: within(initial, from, to),
    firstDate: from,
    lastDate: to,
  );
}
