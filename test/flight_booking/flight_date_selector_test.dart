import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/views/widgets/flight_date_selector.dart';
import 'package:scoutly/l10n/app_localizations.dart';

void main() {
  testWidgets('flight date selector shows seven dates and calendar action',
      (tester) async {
    DateTime? selected;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: FlightDateSelector(
          departureDate: DateTime(2026, 9, 4),
          onSelected: (value) => selected = value,
        ),
      ),
    ));

    expect(find.text('Flight Date'), findsOneWidget);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('flight-date-2026-9-10')),
      findsOneWidget,
    );
    await tester.tap(find.text('5'));
    expect(selected, DateTime(2026, 9, 5));
  });

  testWidgets('round-trip date choices stop at the return date',
      (tester) async {
    DateTime? selected;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: FlightDateSelector(
          departureDate: DateTime(2026, 9, 4),
          lastDate: DateTime(2026, 9, 5),
          onSelected: (date) => selected = date,
        ),
      ),
    ));

    expect(find.text('5'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    await tester.tap(find.text('6'));
    expect(selected, isNull);
  });
}
