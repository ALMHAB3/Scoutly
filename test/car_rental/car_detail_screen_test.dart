import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/car_rental/views/car_detail_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/car_model.dart';
import 'package:scoutly/models/car_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openDetails(WidgetTester tester, CarModel car) async {
    final CarChoice choice = (car: car, params: CarSearchParams.initial());
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateRoute: (_) => MaterialPageRoute(
        settings: RouteSettings(arguments: choice),
        builder: (_) => const CarDetailScreen(),
      ),
    ));
  }

  testWidgets('shows features, about and Book Now', (tester) async {
    await openDetails(
        tester,
        car('1',
            partner: 'Libya Cars',
            gps: true,
            features: ['Bluetooth'],
            description: 'Luxury SUV for long trips.'));
    await tester.pumpAndSettle();
    expect(find.text('BMW X5'), findsOneWidget);
    expect(find.text('Luxury SUV for long trips.'), findsOneWidget);
    for (final label in [
      'AC',
      'GPS',
      'Bluetooth',
      'Book Now',
      '4.8',
      'Provided by Libya Cars',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
  });

  testWidgets('a car that is gone cannot be booked', (tester) async {
    await openDetails(tester, car('1', available: 0));
    await tester.pumpAndSettle();

    expect(find.text('Book Now'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('car-book-now')));
    await tester.pumpAndSettle();
    expect(find.byType(CarDetailScreen), findsOneWidget);
  });
}
