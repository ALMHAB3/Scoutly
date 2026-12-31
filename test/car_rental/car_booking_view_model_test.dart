import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/booking/booking_desk.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/car_rental/view_models/car_booking_view_model.dart';
import 'package:scoutly/features/car_rental/view_models/car_detail_view_model.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/car_model.dart';
import 'package:scoutly/models/car_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../booking/fakes.dart';
import 'fakes.dart';

void main() {
  late FakeBookingRepository bookings;
  late FakeCheckout checkout;
  final params = CarSearchParams(
    city: 'Misrata',
    pickupDate: DateTime(2027, 5, 1, 10),
    returnDate: DateTime(2027, 5, 4, 10),
  );

  CarBookingViewModel open({int available = 1}) {
    final viewModel = CarBookingViewModel(
      car('1', price: 50, available: available),
      params,
      desk: BookingDesk(bookings: bookings),
    );
    addTearDown(viewModel.dispose);
    return viewModel;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    bookings = FakeBookingRepository();
    checkout = FakeCheckout();
  });

  test('books the car for the dates and the price of the page', () async {
    final viewModel = open();
    expect(viewModel.price.totalPrice, 164);
    viewModel.setReturn(DateTime(2027, 5, 6, 10));
    expect(viewModel.price.totalPrice, 264);

    final booking =
        viewModel.book(checkout: checkout.call, confirmedTitle: 'Done');
    expect(viewModel.isBooking, isTrue);
    expect(
        await viewModel.book(checkout: checkout.call, confirmedTitle: 'Done'),
        isNull,
        reason: 'one booking at a time');
    final result = await booking;

    expect(result?.outcome, BookingOutcome.booked);
    expect(result?.reference, startsWith('ZT-C-'));
    expect(viewModel.isBooking, isTrue,
        reason: 'the button must not book again while the page changes');
    expect(checkout.asked, ['264.0 USD BMW X5']);
    final sent = bookings.created!;
    expect(sent.type, BookingType.car);
    expect(sent.subtitle, 'Tripoli');
    expect(sent.date, DateTime(2027, 5, 1, 10));
    expect(sent.endDate, DateTime(2027, 5, 6, 10));
    expect(sent.price, 264);
    expect(sent.partnerListingId, 12);
    expect(sent.bookingDisplayAmount, 264);
    expect(sent.bookingCurrencyCode, 'USD');
    expect(bookings.calls.last, startsWith('announce Done: BMW X5 ZT-C-'));
  });

  test('a car that is gone is not asked for', () async {
    final result = await open(available: 0)
        .book(checkout: checkout.call, confirmedTitle: '');
    expect(result?.outcome, BookingOutcome.soldOut);
    expect(bookings.calls, isEmpty);
  });

  test('can be tried again after a problem', () async {
    final viewModel = open();
    bookings.answer = ApiResult.failure('refused');
    final result =
        await viewModel.book(checkout: checkout.call, confirmedTitle: '');
    expect(result?.outcome, BookingOutcome.failed);
    expect(result?.attemptId, 7);
    expect(viewModel.isBooking, isFalse);
  });

  test('is picked up in the searched city when the car names no place', () {
    expect(open().pickupPlace, 'Tripoli');
    final nameless = CarBookingViewModel(
        CarModel.fromJson(const {'id': '1', 'title': 'BMW X5'}), params,
        desk: BookingDesk(bookings: bookings));
    addTearDown(nameless.dispose);
    expect(nameless.pickupPlace, 'Misrata');
  });

  test('the car page saves the car and removes it again', () async {
    final viewModel = CarDetailViewModel((car: car('1'), params: params));
    addTearDown(viewModel.dispose);

    expect(viewModel.isSaved, isFalse);
    expect(await viewModel.toggleSaved(), isTrue);
    expect(viewModel.isSaved, isTrue);
    expect(FavoritesStore.instance.all.first.title, 'BMW X5');
    expect(await viewModel.toggleSaved(), isFalse);
    expect(viewModel.isSaved, isFalse);
  });

  test('the car page lists what the car has', () {
    final viewModel = CarDetailViewModel((
      car: car('1', transmission: 'manual', features: ['Bluetooth']),
      params: params
    ));
    addTearDown(viewModel.dispose);
    expect(viewModel.features, [CarFeature.ac, CarFeature.bluetooth]);
  });

  test('a pull on the car page reads its price and whether it is still there',
      () async {
    final cars = FakeCarsRepository();
    final viewModel = CarDetailViewModel(
        (car: car('1').withDistanceMeters(900), params: params),
        cars: cars);
    addTearDown(viewModel.dispose);
    cars.onNear = (_) async => [car('2'), car('1', price: 70)];
    expect(await viewModel.refresh(), isTrue);
    expect(cars.calls, ['near Tripoli null']);
    expect(viewModel.car.pricePerDay, 70);
    expect(viewModel.car.distanceMeters, 900);
    expect(viewModel.isSoldOut, isFalse);

    cars.onNear = (_) => throw Exception('no connection');
    expect(await viewModel.refresh(), isFalse);
    expect(viewModel.car.pricePerDay, 70);

    // Only cars that can be rented are listed.
    cars.onNear = (_) async => [car('2')];
    expect(await viewModel.refresh(), isTrue);
    expect(viewModel.car.id, '1');
    expect(viewModel.isSoldOut, isTrue);
  });
}
