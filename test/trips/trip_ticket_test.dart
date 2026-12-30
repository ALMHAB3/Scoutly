import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/trips/view_models/trip_details_view_model.dart';
import 'package:scoutly/features/trips/views/trip_details_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/trip_model.dart';

import '../downloads.dart';
import 'fakes.dart';

void main() {
  final leaves = DateTime.utc(2027, 3, 4, 9, 15);

  Future<void> open(WidgetTester tester, TripModel trip) async {
    tester.view.physicalSize = const Size(600, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: TripDetailsScreen(
        trip: trip,
        create: (trip) =>
            TripDetailsViewModel(trip, trips: FakeTripsRepository()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final download = find.text('تنزيل التذكرة (PDF)');

  testWidgets('the ticket of a booked flight is downloaded', (tester) async {
    final phone = FakePhone();
    await open(
        tester,
        flight(
            leaves: leaves,
            lands: leaves.add(const Duration(minutes: 70)),
            reference: 'ZT-77',
            paid: 160));
    await tester.tap(download);
    await tester.pumpAndSettle();

    expect(
        phone.downloads, [(name: 'scoutly-tickets-ZT-77.pdf', start: '%PDF-')]);
    expect(find.text('حُفظ ملف PDF في مجلد «التنزيلات» على هاتفك.'),
        findsOneWidget);
  });

  testWidgets('there is no ticket without a booking', (tester) async {
    final lands = leaves.add(const Duration(minutes: 70));
    for (final trip in [
      flight(leaves: leaves, lands: lands),
      flight(leaves: leaves, reference: 'ZT-77'),
      flight(
          leaves: leaves,
          lands: lands,
          reference: 'ZT-77',
          status: 'cancelled'),
    ]) {
      await open(tester, trip);
      expect(download, findsNothing);
    }
  });

  test('the ticket shows the flight as it was booked', () {
    final booked =
        flight(leaves: leaves, lands: leaves.add(const Duration(minutes: 70)))
            .toFlight();
    expect((booked.flightNumber, booked.originCode, booked.destinationCity),
        ('ZT410', 'MJI', 'Tunis'));
    expect((booked.departureTime, booked.durationMinutes), (leaves, 70));
  });
}
