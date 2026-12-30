import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/car_rental/views/car_search_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/car_search.dart';

import 'fakes.dart';

void main() {
  testWidgets('shows a live count of matching cars', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CarSearchScreen(
        city: 'Tripoli',
        params: CarSearchParams.initial(city: 'Tripoli'),
        cars: [
          car('1', gps: true, features: ['Bluetooth']),
          car('2', category: 'economy', price: 30, transmission: 'manual'),
          car('3',
              category: 'electric', price: 75, features: ['GPS navigation']),
        ],
      ),
    ));
    await tester.pump();
    expect(find.text('Show 3 Results'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Drop-off Location'), findsNothing);
    expect(find.text('Tripoli'), findsOneWidget);
    expect(find.textContaining('10:00'), findsNWidgets(2));

    await tester.tap(find.text('SUV'));
    await tester.pump();
    expect(find.text('Show 1 Result'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.scrollUntilVisible(
      find.text('GPS'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Clear of the button at the bottom of the screen.
    await tester.ensureVisible(find.text('GPS'));
    await tester.pump();
    await tester.tap(find.text('GPS'));
    await tester.pump();
    expect(find.text('Show 2 Results'), findsOneWidget);
  });
}
