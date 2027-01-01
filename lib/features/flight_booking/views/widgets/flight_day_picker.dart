import 'package:flutter/material.dart';

/// The calendar of a flight: from [first], or today, to two years ahead.
///
/// It opens with [initial], or with the closest day that can be chosen: a
/// form may have been open since yesterday.
Future<DateTime?> pickFlightDay(BuildContext context,
    {required DateTime initial, DateTime? first}) {
  final today = DateUtils.dateOnly(DateTime.now());
  final last = DateTime(today.year + 2, today.month, today.day);
  DateTime within(DateTime day, DateTime from) => day.isBefore(from)
      ? from
      : day.isAfter(last)
          ? last
          : day;
  final from = within(first ?? today, today);
  return showDatePicker(
    context: context,
    initialDate: within(initial, from),
    firstDate: from,
    lastDate: last,
  );
}
