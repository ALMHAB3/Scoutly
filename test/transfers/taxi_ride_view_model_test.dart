import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/transfers/view_models/taxi_ride_view_model.dart';
import 'package:scoutly/models/transfer_model.dart';

import '../trips/fakes.dart' show FakeTripsRepository;
import 'fakes.dart';

final _pickup = DateTime(2027, 11, 27, 10);

void main() {
  TaxiRideViewModel at(Duration fromPickup,
      {Map<String, Object?> more = const {}}) {
    final viewModel = TaxiRideViewModel(
      ride({'pickup_time': _pickup.toIso8601String(), ...more}),
      clock: () => _pickup.add(fromPickup),
    );
    addTearDown(viewModel.dispose);
    return viewModel;
  }

  test('the phase follows the pickup time and the length of the ride', () {
    expect(at(const Duration(days: -2)).phase, TaxiRidePhase.scheduled);
    expect(at(const Duration(minutes: -20)).phase, TaxiRidePhase.soon);
    expect(at(const Duration(minutes: 30)).phase, TaxiRidePhase.onRide);
    expect(at(const Duration(hours: 3)).phase, TaxiRidePhase.finished);
  });

  test('a ride without a length takes an hour', () {
    const more = {'duration_minutes': 0};
    expect(at(const Duration(minutes: 59), more: more).phase,
        TaxiRidePhase.onRide);
    expect(at(const Duration(minutes: 30), more: more).progress, 0.5);
    expect(at(const Duration(minutes: 61), more: more).phase,
        TaxiRidePhase.finished);
    expect(at(Duration.zero, more: more).dropoffAt, DateTime(2027, 11, 27, 11));
  });

  test('counts down in days, hours and minutes', () {
    expect(at(const Duration(days: -2, hours: -3)).countdown,
        (left: 2, unit: TaxiUnit.days));
    expect(at(const Duration(hours: -5, minutes: -50)).countdown,
        (left: 5, unit: TaxiUnit.hours));
    expect(at(const Duration(minutes: -25)).countdown,
        (left: 25, unit: TaxiUnit.minutes));
    expect(at(const Duration(seconds: -5)).countdown,
        (left: 1, unit: TaxiUnit.minutes));
    expect(at(const Duration(minutes: 5)).countdown, isNull);
  });

  test('the bar fills in the hour before pickup, then during the ride', () {
    expect(at(const Duration(days: -1)).progress, 0.04);
    expect(at(const Duration(minutes: -30)).progress, 0.5);
    expect(at(const Duration(minutes: 75)).progress, 0.5);
    expect(at(const Duration(days: 1)).progress, 1);
  });

  test('the driver can be called until the ride is over', () {
    const more = {'driver_phone': ' +218 91 234 5678 '};
    expect(at(const Duration(days: -1), more: more).phone, '+218 91 234 5678');
    expect(at(const Duration(days: 1), more: more).phone, isNull);
    expect(at(const Duration(days: -1), more: {'driver_phone': ' '}).phone,
        isNull);
    expect(at(const Duration(days: -1)).phone, isNull);
  });

  testWidgets('moves on by itself', (tester) async {
    var now = _pickup.subtract(const Duration(minutes: 1));
    final viewModel = TaxiRideViewModel(
        ride({'pickup_time': _pickup.toIso8601String()}),
        clock: () => now);
    var changes = 0;
    viewModel.addListener(() => changes++);
    now = _pickup;
    await tester.pump(const Duration(seconds: 30));

    expect(changes, 1);
    expect(viewModel.phase, TaxiRidePhase.onRide);
    viewModel.dispose();
  });

  group('a pull', () {
    TransferModel booked(String id, [Map<String, Object?> more = const {}]) =>
        ride({
          'id': id,
          'pickup_location': 'Misrata',
          'dropoff_location': 'Tripoli',
          'pickup_time': _pickup.toIso8601String(),
          ...more,
        });

    TaxiRideViewModel open(TransferModel shown, FakeTripsRepository trips) {
      final viewModel =
          TaxiRideViewModel(shown, clock: () => _pickup, trips: trips);
      addTearDown(viewModel.dispose);
      return viewModel;
    }

    test('shows the driver who was chosen since', () async {
      final trips = FakeTripsRepository()
        ..storedTransfers = [
          booked('6', {'pickup_location': 'Sabha', 'driver_name': 'Other'}),
          booked(
              '7', {'driver_name': 'Ali Salem', 'pickup_time': '2027-11-28'}),
        ];
      final viewModel = open(booked('7'), trips);
      expect(viewModel.ride.hasDriver, isFalse);
      expect(await viewModel.refresh(), isTrue);
      expect(viewModel.ride.driverName, 'Ali Salem');
      expect(viewModel.pickupAt.day, 28, reason: 'the pickup can be moved');
      trips.failing.add('transfers');
      expect(await viewModel.refresh(), isFalse);
      expect(viewModel.ride.driverName, 'Ali Salem');
    });

    // Right after paying the page shows the offer, which has another number.
    test('finds the ride that was just booked by its route and time', () async {
      final trips = FakeTripsRepository()
        ..storedTransfers = [
          booked('7', {'pickup_location': 'Sabha', 'driver_name': 'Other'}),
          booked('31', {'driver_name': 'Ali Salem'}),
        ];
      final viewModel = open(booked('7'), trips);
      expect(await viewModel.refresh(), isTrue);
      expect(viewModel.ride.driverName, 'Ali Salem');
    });

    test('never shows another ride', () async {
      final trips = FakeTripsRepository()
        ..storedTransfers = [
          booked('7', {'pickup_location': 'Sabha'}),
          booked('8', {'pickup_time': '2027-11-29T10:00:00'}),
        ];
      final viewModel = open(booked('7'), trips);
      expect(await viewModel.refresh(), isFalse);
      expect(viewModel.ride.pickupLocation, 'Misrata');
    });
  });
}
