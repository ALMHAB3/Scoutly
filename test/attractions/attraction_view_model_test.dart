import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/booking/booking_desk.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/attractions/view_models/attraction_view_model.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/payment_attempt_receipt.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../booking/fakes.dart';
import 'fakes.dart';

AttractionModel _museum(Map<String, Object?> more) => AttractionModel.fromJson({
      'id': 'museum',
      'name': 'Red Castle',
      'name_ar': 'السراي الحمراء',
      'city': 'Tripoli',
      'country': 'Libya',
      'category': 'museum',
      'latitude': 32.89,
      'longitude': 13.18,
      'entry_fee': 5,
      'partner_listing_id': 4,
      ...more,
    });

void main() {
  late FakeAttractionsRepository places;
  late FakeBookingRepository bookings;
  final checkouts = <Object>[];

  Future<PaymentAttemptReceipt?> pay(
      {required charge, required description, required reference}) async {
    checkouts.add((charge.amount, charge.currency, description));
    return const PaymentAttemptReceipt(
        attemptId: 7, paid: true, status: 'success');
  }

  AttractionViewModel open([Map<String, Object?> more = const {}]) {
    final viewModel = AttractionViewModel(
      _museum(more),
      places: places,
      desk: BookingDesk(bookings: bookings),
      now: () => DateTime(2027, 12, 31, 23, 30),
    );
    addTearDown(viewModel.dispose);
    return viewModel;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    places = FakeAttractionsRepository();
    bookings = FakeBookingRepository();
    checkouts.clear();
  });

  test('counts a visit of our own places only', () async {
    await open().recordVisit();
    await open({'source_provider': 'geoapify'}).recordVisit();

    expect(places.calls, ['visit museum']);
  });

  test('a visit that cannot be counted does not matter', () async {
    final viewModel = AttractionViewModel(_museum(const {}),
        places: _NoVisits(), desk: BookingDesk(bookings: bookings));
    addTearDown(viewModel.dispose);

    await viewModel.recordVisit();
  });

  test('books tomorrow after the entry fee is paid', () async {
    final result =
        await open().book(language: 'ar', confirmedTitle: 'تم', checkout: pay);

    expect(result?.outcome, BookingOutcome.booked);
    expect(checkouts, [(5.0, 'USD', 'السراي الحمراء')]);
    final booking = bookings.created!;
    expect(booking.title, 'السراي الحمراء');
    expect(booking.date, DateTime(2028, 1, 1));
    expect(booking.endDate, DateTime(2028, 1, 2));
    expect(booking.price, 5);
    expect(booking.partnerListingId, 4);
    expect(booking.refCode, startsWith('ZT-A-'));
  });

  test('a place without a known fee is booked without a payment', () async {
    final result = await open({'entry_fee': null})
        .book(language: 'en', confirmedTitle: 'Booked', checkout: pay);

    expect(result?.outcome, BookingOutcome.booked);
    expect(checkouts, isEmpty);
  });

  test('is not booked twice at the same time', () async {
    final free = Completer<ApiResult<bool>>();
    final viewModel = AttractionViewModel(_museum(const {}),
        places: places, desk: BookingDesk(bookings: _Slow(free.future)));
    addTearDown(viewModel.dispose);

    final first =
        viewModel.book(language: 'en', confirmedTitle: '', checkout: pay);
    expect(viewModel.isBooking, isTrue);
    expect(
        await viewModel.book(language: 'en', confirmedTitle: '', checkout: pay),
        isNull);

    free.complete(ApiResult.success(false));
    expect((await first)?.outcome, BookingOutcome.taken);
    expect(viewModel.isBooking, isFalse);
  });

  test('is saved under the name in the language of the app', () async {
    final viewModel = open();
    expect(viewModel.isFavorite, isFalse);

    viewModel.toggleFavorite(language: 'ar');
    await pumpEventQueue();

    expect(viewModel.isFavorite, isTrue);
    final saved = FavoritesStore.instance.all
        .firstWhere((favorite) => favorite.id == 'museum');
    expect(saved.title, 'السراي الحمراء');
    expect(saved.type, 'attraction');
    viewModel.toggleFavorite(language: 'ar');
    await pumpEventQueue();
    expect(viewModel.isFavorite, isFalse);
  });

  test('is shown on the map when its position is known', () {
    final place = open({'rating': 4.5}).onMap(language: 'en');
    expect(place?.title, 'Red Castle');
    expect(place?.rating, 4.5);
    expect((place?.latitude, place?.longitude), (32.89, 13.18));

    expect(open({'latitude': 0, 'longitude': 0}).onMap(language: 'en'), isNull);
  });
}

class _NoVisits extends FakeAttractionsRepository {
  @override
  Future<void> recordVisit(String id) async => throw Exception('no connection');
}

class _Slow extends FakeBookingRepository {
  _Slow(this._free);

  final Future<ApiResult<bool>> _free;

  @override
  Future<ApiResult<bool>> isFree(BookingModel booking) => _free;
}
