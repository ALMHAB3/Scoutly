import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/trips/view_models/my_trips_view_model.dart';
import 'package:scoutly/features/trips/views/my_trips_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/transfer_model.dart';

import 'trips/fakes.dart';

void main() {
  testWidgets('My Trips displays and opens a saved transfer', (tester) async {
    final transfer = TransferModel(
      id: 'transfer-widget-1',
      vehicleType: 'sedan',
      vehicleName: 'Airport sedan',
      maxPassengers: 3,
      maxLuggage: 2,
      price: 24,
      pickupLocation: 'Tripoli Airport',
      dropoffLocation: 'Old Town Hotel',
      pickupTime: DateTime.now().add(const Duration(days: 3)),
      durationMinutes: 35,
      providerName: 'Partner Ride',
    );
    final trips = FakeTripsRepository()..storedTransfers = [transfer];

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MyTripsScreen(create: () => MyTripsViewModel(trips: trips)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Tripoli Airport → Old Town Hotel'), findsOneWidget);
    await tester.tap(find.text('Tripoli Airport → Old Town Hotel'));
    await tester.pumpAndSettle();
    expect(find.text('Vehicle: sedan'), findsOneWidget);
    expect(find.text('35 min'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('My Trips does not offer the day planner', (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MyTripsScreen(
          create: () => MyTripsViewModel(trips: FakeTripsRepository())),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('plan-trip-card')), findsNothing);
  });
}
