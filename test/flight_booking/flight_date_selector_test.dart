import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/views/widgets/flight_date_selector.dart';
import 'package:scoutly/l10n/app_localizations.dart';

void main() {
  final today = DateUtils.dateOnly(DateTime.now());
  DateTime after(int days) =>
      DateTime(today.year, today.month, today.day + days);

  Finder card(DateTime day) =>
      find.byKey(ValueKey('flight-date-${day.year}-${day.month}-${day.day}'));

  DateTime? leaving, back;
  setUp(() => leaving = back = null);

  Future<void> show(WidgetTester tester, DateTime departure,
          {DateTime? returnDate}) =>
      tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: FlightDateSelector(
            departureDate: departure,
            returnDate: returnDate,
            onSelected: (day) => leaving = day,
            onReturnSelected: (day) => back = day,
          ),
        ),
      ));

  /// Chooses [day] in the open calendar, in the month that it shows.
  Future<void> choose(WidgetTester tester, DateTime day) async {
    await tester.tap(find.descendant(
        of: find.byType(DatePickerDialog), matching: find.text('${day.day}')));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  testWidgets('offers the days before and after the chosen one',
      (tester) async {
    await show(tester, after(30));

    expect(find.text('Flight Date'), findsOneWidget);
    for (var day = 27; day <= 33; day++) {
      expect(card(after(day)), findsOneWidget, reason: '$day');
    }
    expect(card(after(26)), findsNothing);
    expect(card(after(34)), findsNothing);
    await tester.tap(card(after(28)));
    expect(leaving, after(28));
    await tester.tap(card(after(32)));
    expect(leaving, after(32));
    expect(find.text('Return'), findsNothing);
  });

  testWidgets('offers no day that is over', (tester) async {
    for (final chosen in [0, 1, 2]) {
      await show(tester, after(chosen));
      expect(card(today), findsOneWidget, reason: '$chosen');
      expect(card(after(6)), findsOneWidget, reason: '$chosen');
      expect(card(after(-1)), findsNothing, reason: '$chosen');
    }
  });

  testWidgets('a round trip can leave after the way back', (tester) async {
    await show(tester, after(30), returnDate: after(31));
    await tester.tap(card(after(33)));
    expect(leaving, after(33));
  });

  testWidgets('the way back is shown and can be changed', (tester) async {
    // Far from the end of a month, so the calendar shows both days.
    final departure = DateTime(today.year, today.month + 2, 10);
    final returnDate = DateTime(departure.year, departure.month, 14);
    await show(tester, departure, returnDate: returnDate);

    await tester.tap(find.byKey(const ValueKey('flight-return-date')));
    await tester.pumpAndSettle();
    // Not before leaving.
    await choose(tester, DateTime(departure.year, departure.month, 9));
    expect(back, returnDate);

    await tester.tap(find.byKey(const ValueKey('flight-return-date')));
    await tester.pumpAndSettle();
    await choose(tester, DateTime(departure.year, departure.month, 20));
    expect(back, DateTime(departure.year, departure.month, 20));
    expect(leaving, isNull);
  });

  testWidgets('the calendar opens for a day that is over', (tester) async {
    await show(tester, after(-3));
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(leaving, today);
  });
}
