import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/booking/booking_desk.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_booking_view_model.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_detail_view_model.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/review_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../booking/fakes.dart';
import 'fakes.dart';

final _review = ReviewModel(
  id: '1',
  itemId: '1',
  itemType: 'hotel',
  userName: 'Huda',
  rating: 5,
  comment: 'Lovely',
  createdAt: DateTime(2027),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('hotel page', () {
    late FakeHotelsRepository hotels;

    HotelDetailViewModel open(
        {Map<String, Object?> more = const {}, int rooms = 1}) {
      final viewModel = HotelDetailViewModel(
          (hotel: hotel('1', more), params: stay(rooms: rooms)),
          hotels: hotels);
      addTearDown(viewModel.dispose);
      return viewModel;
    }

    setUp(() => hotels = FakeHotelsRepository());

    test('can be booked when it has the rooms and a price', () {
      expect(open(rooms: 4).canBook, isTrue);
      expect(open(rooms: 5).isSoldOut, isTrue);
      expect(open(rooms: 5).canBook, isFalse);
      expect(open(rooms: 5, more: {'availability_known': false}).isSoldOut,
          isFalse);
      final unpriced = open(more: {'price_per_night': null});
      expect((unpriced.isSoldOut, unpriced.canBook), (false, false));
    });

    test('reads the reviews, again after a new one', () async {
      hotels.onReviews = ApiResult.failure('no');
      final viewModel = open();
      final reading = viewModel.loadReviews();
      expect(viewModel.isReadingReviews, isTrue);
      await reading;
      expect(viewModel.isReadingReviews, isFalse);
      expect(viewModel.reviews, isNull);

      hotels.onReviews = ApiResult.success([_review]);
      await viewModel.loadReviews();
      expect(viewModel.reviews, [_review]);
      expect(hotels.calls, ['reviews 1', 'reviews 1']);
    });

    test('saves the hotel and removes it again', () async {
      final viewModel = open();
      expect(viewModel.isSaved, isFalse);
      expect(await viewModel.toggleSaved(), isTrue);
      expect(viewModel.isSaved, isTrue);
      final saved = FavoritesStore.instance.all.first;
      expect(
          (saved.id, saved.title, saved.type), ('hotel:1', 'Hotel 1', 'hotel'));
      expect(await viewModel.toggleSaved(), isFalse);
      expect(viewModel.isSaved, isFalse);
    });
  });

  group('booking', () {
    late FakeBookingRepository bookings;
    late FakeCheckout checkout;

    HotelBookingViewModel open(
        {Map<String, Object?> more = const {}, int rooms = 2}) {
      final viewModel = HotelBookingViewModel(
        hotel('1', {'tax_and_fees_percentage': 12, 'address': 'Sea', ...more}),
        stay(rooms: rooms),
        desk: BookingDesk(bookings: bookings),
      );
      addTearDown(viewModel.dispose);
      return viewModel;
    }

    setUp(() {
      bookings = FakeBookingRepository();
      checkout = FakeCheckout();
    });

    test('books the stay for the price of the page', () async {
      final viewModel = open();
      expect(viewModel.price.subtotal, 600);
      expect(viewModel.charge, (amount: 672.0, currency: 'USD'));

      final booking =
          viewModel.book(checkout: checkout.call, confirmedTitle: 'Done');
      expect(viewModel.isBooking, isTrue);
      expect(
          await viewModel.book(checkout: checkout.call, confirmedTitle: 'Done'),
          isNull,
          reason: 'one booking at a time');
      final result = await booking;

      expect(result?.outcome, BookingOutcome.booked);
      expect(result?.reference, startsWith('ZT-H-'));
      expect(viewModel.isBooking, isTrue,
          reason: 'the button must not book again while the page changes');
      expect(checkout.asked, ['672.0 USD Hotel 1']);
      final sent = bookings.created!;
      expect(sent.type, BookingType.hotel);
      expect(sent.subtitle, 'Sea');
      expect(sent.date, DateTime(2027, 5, 1));
      expect(sent.endDate, DateTime(2027, 5, 4));
      expect((sent.price, sent.rooms), (672, 2));
      expect(sent.bookingDisplayAmount, 672);
      expect(sent.bookingCurrencyCode, 'USD');
    });

    test('charges a price in another currency in the one of the customer',
        () async {
      final viewModel = open(more: {'price_currency': 'EUR'});
      expect(viewModel.charge.currency, 'USD');
      expect(viewModel.charge.amount, greaterThan(672));
      await viewModel.book(checkout: checkout.call, confirmedTitle: 'Done');
      expect(bookings.created!.price, 672, reason: 'in the hotel currency');
    });

    test('does not ask for more rooms than there are', () async {
      final viewModel = open(rooms: 5);
      final result =
          await viewModel.book(checkout: checkout.call, confirmedTitle: 'Done');
      expect(result?.outcome, BookingOutcome.soldOut);
      expect(bookings.calls, isEmpty);
      expect(viewModel.isBooking, isFalse);
    });

    test('lets the customer try again after a problem', () async {
      final viewModel = open(more: {'address': ''});
      checkout.receipt = null;
      final result =
          await viewModel.book(checkout: checkout.call, confirmedTitle: 'Done');
      expect(result?.outcome, BookingOutcome.unpaid);
      expect(viewModel.isBooking, isFalse);
    });
  });

  test('a pull reads the reviews again, and keeps them without an answer',
      () async {
    final hotels = FakeHotelsRepository()
      ..onReviews = ApiResult.success([
        ReviewModel.fromJson(const {'id': 1, 'rating': 5})
      ]);
    final viewModel = HotelDetailViewModel((hotel: hotel('1'), params: stay()),
        hotels: hotels);
    addTearDown(viewModel.dispose);
    await viewModel.loadReviews();
    final readings = <bool>[];
    viewModel.addListener(() => readings.add(viewModel.isReadingReviews));
    expect(await viewModel.refresh(), isTrue);
    expect(hotels.calls, ['reviews 1', 'reviews 1']);
    hotels.onReviews = ApiResult.failure('offline');
    expect(await viewModel.refresh(), isFalse);
    expect(viewModel.reviews, hasLength(1));
    expect(readings, everyElement(isFalse));
  });
}
