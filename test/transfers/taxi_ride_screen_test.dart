import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/admin/view_models/transfer_driver_view_model.dart';
import 'package:scoutly/features/transfers/view_models/taxi_ride_view_model.dart';
import 'package:scoutly/features/transfers/views/taxi_ride_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/transfer_model.dart';

final _pickup = DateTime(2026, 11, 27, 10);

TransferModel _ride(Map<String, dynamic> extra) => TransferModel.fromJson({
      'id': '7',
      'vehicle_type': 'sedan',
      'provider_name': 'Libya Cars',
      'pickup_location': 'Misrata',
      'dropoff_location': 'Tripoli',
      'pickup_time': _pickup.toIso8601String(),
      'duration_minutes': 150,
      'price': 45,
      ...extra,
    });

Future<void> _show(WidgetTester tester, TransferModel ride) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: TaxiRideScreen(
      ride: ride,
      showMapTiles: false,
      create: (ride) => TaxiRideViewModel(ride,
          clock: () => _pickup.subtract(const Duration(days: 1))),
    ),
  ));
  await tester.pump();
}

void main() {
  test('reads driver, car and route details from the API', () {
    final ride = _ride({
      'driver_name': 'Ali Salem',
      'driver_phone': '+218 91 234 5678',
      'vehicle_plate': '5-12345',
      'vehicle_color': 'White',
      'pickup_lat': 32.37,
      'pickup_lng': 15.09,
      'dropoff_lat': '32.88',
      'dropoff_lng': '13.19',
    });
    expect(ride.hasDriver, isTrue);
    expect(ride.vehiclePlate, '5-12345');
    expect(ride.hasRoutePoints, isTrue);
    expect(ride.dropoffLat, 32.88);
    expect(_ride({'vehicle_plate': ''}).vehiclePlate, isNull);
  });

  testWidgets('shows a pending note and no call buttons before a driver is set',
      (tester) async {
    await _show(tester, _ride({}));

    expect(find.byKey(const ValueKey('taxi-driver-pending')), findsOneWidget);
    expect(
        find.text('A driver will be assigned before pickup'), findsOneWidget);
    expect(find.byKey(const ValueKey('taxi-call')), findsNothing);
    expect(find.byKey(const ValueKey('taxi-ride-map')), findsNothing);
    // The timeline sits lower in the sheet: pull the sheet up to see it.
    await tester.drag(
        find.byKey(const ValueKey('taxi-ride-sheet')), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for the taxi company'), findsOneWidget);
  });

  testWidgets('both ends of the ride are easy to tap on the map',
      (tester) async {
    await _show(
        tester,
        _ride({
          'pickup_lat': 32.37,
          'pickup_lng': 15.09,
          'dropoff_lat': 32.88,
          'dropoff_lng': 13.19,
        }));
    final sheet = find.text('Show on Google Maps');
    for (final (pin, name) in [
      ('ride-pickup', 'Misrata'),
      ('ride-dropoff', 'Tripoli')
    ]) {
      // Next to the drawn pin, not on it.
      await tester.tapAt(
          tester.getCenter(find.byKey(ValueKey(pin))) + const Offset(0, -20));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(sheet, findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(BottomSheet), matching: find.text(name)),
          findsOneWidget);
      Navigator.of(tester.element(sheet)).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(sheet, findsNothing);
    }
  });

  testWidgets('shows the driver, the plate and the contact buttons',
      (tester) async {
    await _show(
        tester,
        _ride({
          'driver_name': 'Ali Salem',
          'driver_phone': '+218 91 234 5678',
          'vehicle_plate': '5-12345',
          'vehicle_color': 'White',
          'pickup_lat': 32.37,
          'pickup_lng': 15.09,
          'dropoff_lat': 32.88,
          'dropoff_lng': 13.19,
        }));

    expect(find.byKey(const ValueKey('taxi-driver-card')), findsOneWidget);
    expect(find.text('5-12345'), findsOneWidget);
    expect(find.byKey(const ValueKey('taxi-call')), findsOneWidget);
    expect(find.byKey(const ValueKey('taxi-message')), findsOneWidget);
    expect(find.byKey(const ValueKey('taxi-ride-map')), findsOneWidget);
    // The road of the ride is asked for.
    await tester.pump(Duration.zero);
  });

  test('finds the ride id in a partner reservation id', () {
    expect(transferIdFromReservation('transfer-42'), 42);
    expect(transferIdFromReservation('booking-42'), isNull);
  });
}
