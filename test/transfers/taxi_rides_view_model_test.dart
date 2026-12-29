import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:scoutly/core/booking/booking_desk.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/transfers/view_models/taxi_rides_view_model.dart';
import 'package:scoutly/features/transfers/view_models/taxi_route_view_model.dart';

import '../booking/fakes.dart';
import 'fakes.dart';

TaxiRoute _route({int passengers = 2}) => TaxiRoute(
      pickup: const TaxiPlace('My street',
          city: 'Misrata', point: LatLng(32.36, 15.21)),
      destination: const TaxiPlace('Their house', point: LatLng(32.8, 13.2)),
      pickupTime: DateTime(2027, 5, 6, 8),
      passengers: passengers,
    );

void main() {
  late FakeTransfersRepository transfers;
  late TaxiRidesViewModel viewModel;
  late FakeCheckout checkout;

  setUp(() {
    transfers = FakeTransfersRepository();
    viewModel = TaxiRidesViewModel(transfers: transfers);
    checkout = FakeCheckout();
  });
  tearDown(() => viewModel.dispose());

  test('finds rides between the cities, for the stops of the customer',
      () async {
    final searching = viewModel.search(_route());
    expect(viewModel.isSearching, isTrue);
    await searching;

    expect(transfers.calls, ['rides Misrata Their house 6 2']);
    expect(viewModel.isSearching, isFalse);
    expect(viewModel.isShown, isTrue);
    final found = viewModel.rides.single;
    expect(found.pickupLocation, 'My street');
    expect(found.dropoffLocation, 'Their house');
    expect(found.pickupTime, DateTime(2027, 5, 6, 8));
    expect(found.pickupLat, 32.36);
    expect(found.dropoffLng, 13.2);

    viewModel.hide();
    expect(viewModel.isShown, isFalse);
  });

  test('the rides appear once the page is no longer covered', () async {
    await viewModel.search(_route(), waiting: <T>(load) async {
      final found = await load();
      expect(viewModel.isSearching, isFalse);
      expect(viewModel.isShown, isFalse);
      return found;
    });
    expect(viewModel.isShown, isTrue);
  });

  test('leaves out cars that are too small', () async {
    transfers.onRides = () async => [
          ride({'id': 'small', 'max_passengers': 3}),
          ride({'id': 'big', 'max_passengers': 8}),
        ];
    await viewModel.search(_route(passengers: 5));
    expect([for (final ride in viewModel.rides) ride.id], ['big']);
  });

  test('an answer that cannot be read leaves no rides, and no endless wait',
      () async {
    await viewModel.search(_route());
    transfers.onRides = () async => throw const FormatException();
    await viewModel.search(_route());

    expect(viewModel.isSearching, isFalse);
    expect(viewModel.isShown, isTrue);
    expect(viewModel.rides, isEmpty);
  });

  test('checks, takes the payment and books the ride', () async {
    await viewModel.search(_route());
    final booking =
        viewModel.book(viewModel.rides.single, checkout: checkout.call);
    expect(viewModel.bookingId, '7');
    expect(
        await viewModel.book(viewModel.rides.single, checkout: checkout.call),
        isNull,
        reason: 'one booking at a time');
    final result = await booking;

    expect(result?.outcome, BookingOutcome.booked);
    expect(result?.reference, startsWith('ZT-T-'));
    expect(checkout.asked, ['45.0 USD Libya Cars - Toyota Camry']);
    expect(transfers.calls.skip(1), ['free', 'book for 2 paid by 7']);
    expect(transfers.booked?.pickupLocation, 'My street');
    expect(viewModel.passengers, 2);
  });

  test('says what went wrong and lets the customer try again', () async {
    await viewModel.search(_route());
    Future<BookingResult?> book() =>
        viewModel.book(viewModel.rides.single, checkout: checkout.call);

    transfers.free = ApiResult.success(false);
    expect((await book())?.outcome, BookingOutcome.taken);
    transfers.free = ApiResult.failure('no');
    expect((await book())?.error, 'no');
    expect(checkout.asked, isEmpty);

    transfers.free = ApiResult.success(true);
    checkout.receipt = null;
    expect((await book())?.outcome, BookingOutcome.unpaid);
    expect(viewModel.bookingId, isNull);
  });

  test('keeps the payment of a ride that could not be booked', () async {
    await viewModel.search(_route());
    transfers.answer = ApiResult.failure('refused');
    final result =
        await viewModel.book(viewModel.rides.single, checkout: checkout.call);
    expect(result?.outcome, BookingOutcome.failed);
    expect(result?.attemptId, 7);
    expect(result?.error, 'refused');
    expect(viewModel.bookingId, isNull);
  });
}
