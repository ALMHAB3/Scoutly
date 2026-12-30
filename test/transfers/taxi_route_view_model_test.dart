import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/transfers/view_models/taxi_route_view_model.dart';

import 'fakes.dart';

const _harbour = LatLng(32.36, 15.21);
const _market = LatLng(32.38, 15.10);

void main() {
  late FakeTransfersRepository transfers;

  TaxiRouteViewModel open({String? from, String? to}) {
    final viewModel = TaxiRouteViewModel(
      from: from,
      to: to,
      transfers: transfers,
      now: () => DateTime(2027, 5, 1, 9, 30),
    );
    addTearDown(viewModel.dispose);
    return viewModel;
  }

  setUp(() => transfers = FakeTransfersRepository());

  test('known cities are placed on the map', () {
    final viewModel = open(from: ' Misrata ', to: 'nowhere');

    expect(viewModel.pickup.text, 'Misrata');
    expect(viewModel.pickup.city, 'Misrata');
    expect(viewModel.pickup.point, isNotNull);
    expect(viewModel.destination.text, 'nowhere');
    expect(viewModel.destination.point, isNull);
    expect(viewModel.distanceKm, isNull);
  });

  test('tells the distance and the time by car', () {
    final viewModel = open(from: 'Misrata', to: 'Tripoli');
    expect(viewModel.distanceKm, closeTo(179, 1));
    // 1.3 times the straight line, at 80 km/h between cities.
    expect(viewModel.driveMinutes, 175);

    viewModel.type(TaxiStop.destination, 'Misrata');
    expect(viewModel.distanceKm, 0);
    expect(viewModel.driveMinutes, 1);
  });

  test('picks the customer up where they are', () async {
    final viewModel = open();
    final locating = viewModel.useMyLocation();
    expect(viewModel.isLocating, isTrue);
    expect(await viewModel.useMyLocation(), isNull);
    expect(await locating, isNull);

    expect(transfers.calls, ['position']);
    expect(viewModel.isLocating, isFalse);
    expect(viewModel.isPickupHere, isTrue);
    expect(viewModel.pickup.text, 'Tripoli street');
    expect(viewModel.pickup.city, 'Misrata');
    expect(viewModel.pickup.point, const LatLng(32.37, 15.09));

    viewModel.type(TaxiStop.pickup, 'home');
    expect(viewModel.isPickupHere, isFalse);
  });

  test('says why the customer cannot be found', () async {
    transfers.here = null;
    final viewModel = open();
    expect(
        await viewModel.useMyLocation(), CurrentLocationError.permissionDenied);
    expect(viewModel.isLocating, isFalse);
    expect(viewModel.pickup.text, isEmpty);
  });

  test('a tap on the map sets the destination, or the chosen stop', () async {
    final viewModel = open(from: 'Misrata');
    await viewModel.choose(_harbour);
    expect(viewModel.destination.point, _harbour);

    viewModel.aimAt(TaxiStop.pickup);
    expect(viewModel.target, TaxiStop.pickup);
    await viewModel.choose(_market);
    expect(viewModel.pickup.point, _market);
    expect(viewModel.isPickupHere, isFalse);
    expect(viewModel.target, TaxiStop.destination);
  });

  test('without an address a point is called after its city', () async {
    transfers.onAddress = (_, __) async => null;
    final viewModel = open(from: 'Misrata');
    await viewModel.choose(_harbour);
    expect(viewModel.destination.text, 'Misrata');
  });

  test('a slow address does not replace what was typed meanwhile', () async {
    final slow = Completer<String?>();
    transfers.onAddress = (_, __) => slow.future;
    final viewModel = open(from: 'Misrata');
    final choosing = viewModel.choose(_harbour);
    expect(viewModel.destination.point, _harbour);
    viewModel.type(TaxiStop.destination, 'Tripoli');
    slow.complete('Harbour');
    await choosing;

    expect(viewModel.destination.text, 'Tripoli');
    expect(viewModel.destination.city, 'Tripoli');
  });

  test('a slow address follows its point when the stops are swapped', () async {
    final slow = Completer<String?>();
    transfers.onAddress = (_, __) => slow.future;
    final viewModel = open(from: 'Misrata');
    final choosing = viewModel.choose(_harbour);
    viewModel.swap();
    slow.complete('Harbour');
    await choosing;

    expect(viewModel.pickup.text, 'Harbour');
    expect(viewModel.pickup.point, _harbour);
    expect(viewModel.destination.text, 'Misrata');
    expect(viewModel.isPickupHere, isFalse);
  });

  test('is complete with both stops, whatever the map knows', () {
    final viewModel = open(from: 'home', to: ' ');
    expect(viewModel.route, isNull);

    viewModel
      ..type(TaxiStop.destination, ' work ')
      ..setPassengers(3)
      ..setPickupTime(DateTime(2027, 5, 6, 8));
    final route = viewModel.route!;
    expect(route.from, 'home');
    expect(route.to, 'work');
    expect(route.passengers, 3);
    expect(route.pickupTime, DateTime(2027, 5, 6, 8));
  });

  test('starts three days from now', () {
    expect(open().pickupTime, DateTime(2027, 5, 4, 9, 30));
  });
}
