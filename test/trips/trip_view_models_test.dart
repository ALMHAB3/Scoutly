import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/flight_booking/data/flight_search_history.dart';
import 'package:scoutly/features/hotel_booking/data/hotel_search_history.dart';
import 'package:scoutly/features/trips/view_models/booking_details_view_model.dart';
import 'package:scoutly/features/trips/view_models/last_search_view_model.dart';
import 'package:scoutly/features/trips/view_models/offer_view_model.dart';
import 'package:scoutly/features/trips/view_models/plan_trip_view_model.dart';
import 'package:scoutly/features/trips/view_models/itinerary_view_model.dart';
import 'package:scoutly/features/trips/view_models/trip_details_view_model.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/travel_package_model.dart';
import 'package:scoutly/models/travel_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../home/fakes.dart' show FakeHomeRepository, offer;
import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeTripsRepository trips;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    trips = FakeTripsRepository();
  });

  group('cancelling a flight', () {
    test('is offered before it starts only', () {
      expect(TripDetailsViewModel(flight(), trips: trips).canCancel, isTrue);
      expect(
          TripDetailsViewModel(flight(status: 'cancelled'), trips: trips)
              .canCancel,
          isFalse);
    });

    test('is noted among the notifications', () async {
      final page = TripDetailsViewModel(flight(), trips: trips);
      final first = page.cancel(note: 'Cancelled');
      expect(page.isCancelling, isTrue);
      expect(await page.cancel(note: 'Cancelled'), isNull);
      expect((await first)?.isSuccess, isTrue);
      expect(trips.calls, ['cancel flight 41', 'note Cancelled MJI → TUN']);
      expect(page.isCancelling, isFalse);
    });

    test('a refusal is not noted', () async {
      trips.failing.add('cancel');
      final result = await TripDetailsViewModel(flight(), trips: trips)
          .cancel(note: 'Cancelled');
      expect(result?.errorMessage, 'cancel flight 41 refused');
      expect(trips.calls, ['cancel flight 41']);
    });
  });

  test('a pull on a flight reads its present state', () async {
    trips.storedFlights = [
      flight(id: 40),
      flight(id: 41, status: 'cancelled'),
    ];
    final page = TripDetailsViewModel(flight(), trips: trips);
    var changes = 0;
    page.addListener(() => changes++);
    expect(page.canCancel, isTrue);
    expect(await page.refresh(), isTrue);
    expect((page.trip.id, page.canCancel, changes), (41, false, 1));
    trips.failing.add('flights');
    expect(await page.refresh(), isFalse);
    trips.failing.clear();
    trips.storedFlights = [];
    expect(await page.refresh(), isFalse);
    expect(page.trip.id, 41);
  });

  test('cancelling a booking', () async {
    final sheet = BookingDetailsViewModel(booking(), trips: trips);
    trips.failing.add('cancel');
    expect((await sheet.cancel())?.isFailure, isTrue);
    expect(sheet.isCancelling, isFalse);
    trips.failing.clear();
    final first = sheet.cancel();
    expect(await sheet.cancel(), isNull);
    expect((await first)?.isSuccess, isTrue);
    expect(trips.calls, ['cancel booking 82', 'cancel booking 82']);
  });

  group('the schedule', () {
    test('lists what is still to come, day by day', () async {
      final start = DateTime(2027, 5, 1);
      trips
        ..storedFlights = [
          flight(leaves: start.add(const Duration(days: 1))),
          flight(status: 'cancelled'),
        ]
        ..storedBookings = [
          booking(date: start.add(const Duration(days: 2))),
          booking(date: start, type: BookingType.car),
          booking(status: 'completed'),
        ];
      final schedule = ItineraryViewModel(trips: trips);
      await schedule.reload();
      expect([
        for (final entry in schedule.items!) (entry.type, entry.title),
      ], [
        (BookingType.car, 'Harbor Hotel'),
        (null, 'MJI → TUN'),
        (BookingType.hotel, 'Harbor Hotel'),
      ]);
      expect([
        for (var i = 0; i < 3; i++) schedule.startsDay(i),
      ], [
        true,
        true,
        true
      ]);
    });

    test('two bookings of one day share its heading', () async {
      trips.storedBookings = [
        booking(date: DateTime(2027, 5, 1, 9)),
        booking(date: DateTime(2027, 5, 1, 18)),
      ];
      final schedule = ItineraryViewModel(trips: trips);
      await schedule.reload();
      expect((schedule.startsDay(0), schedule.startsDay(1)), (true, false));
    });

    test('one missing answer makes it incomplete, so it is not shown',
        () async {
      trips.failing.add('bookings');
      final schedule = ItineraryViewModel(trips: trips);
      await schedule.reload();
      expect(schedule.error, 'bookings refused');
      expect(schedule.items, isNull);
    });
  });

  group('planning a trip', () {
    late FakeTripPlanRepository plans;
    setUp(() => plans = FakeTripPlanRepository());

    test('the saved preferences fill the form', () async {
      for (final (wanted, city) in [
        (' مصراتة ', 'Misrata'),
        ('misrata', 'Misrata'),
        ('Paris', null),
      ]) {
        plans.preferences = TravelPreferences(
            preferredDestination: wanted, travelPace: 'relaxed');
        final form = PlanTripViewModel(plans: plans);
        expect(form.isLoading, isTrue);
        await form.load();
        expect((form.isLoading, form.city, form.preferences.travelPace),
            (false, city, 'relaxed'));
      }
      plans.preferences = null;
      final form = PlanTripViewModel(plans: plans);
      await form.load();
      expect((form.isLoading, form.city), (false, null));
    });

    test('the city and the days are needed', () async {
      final form = PlanTripViewModel(plans: plans);
      expect(await form.plan(), isNull);
      form.city = 'Misrata';
      expect(form.isComplete, isFalse);
      form.days = 2;
      expect(form.isComplete, isTrue);
      final first = form.plan();
      expect(form.isPlanning, isTrue);
      expect(await form.plan(), isNull);
      expect((await first)?.isSuccess, isTrue);
      expect(plans.asked, ['Misrata 2 balanced null']);
    });

    test('a plan belongs to the choices above it', () async {
      final form = PlanTripViewModel(plans: plans);
      for (final change in <VoidCallback>[
        () => form.city = 'Benghazi',
        () => form.days = 3,
        () => form.startDate = DateTime(2027, 5, 1),
        () => form.startDate = null,
        () =>
            form.preferences = form.preferences.copyWith(travelPace: 'relaxed'),
      ]) {
        form
          ..city = 'Misrata'
          ..days = 2;
        await form.plan();
        expect(form.hasAnswer, isTrue);
        change();
        expect(form.hasAnswer, isFalse);
      }
    });

    test('an answer without days says why', () async {
      plans.answer = {
        'type': 'itinerary',
        'days': [],
        'warnings': [
          {
            'message': {'en': 'Nothing matches.', 'ar': 'لا يوجد ما يناسبك.'},
          },
        ],
      };
      final form = PlanTripViewModel(plans: plans)
        ..city = 'Misrata'
        ..days = 2;
      await form.plan();
      expect(form.itinerary, isNull);
      expect(form.warnings('en'), ['Nothing matches.']);

      plans.answer = null;
      expect((await form.plan())?.errorMessage, 'over');
      expect(form.hasAnswer, isFalse);
    });
  });

  group('an offer', () {
    final package = TravelPackage.fromJson({
      'id': 'ghadames',
      'title': 'Ghadames',
      'title_ar': 'غدامس',
      'location': 'Ghadames',
      'country': 'Libya',
    });

    test('is saved and removed again', () async {
      final favorites = FavoritesStore.instance..clear();
      final page = OfferViewModel(package, trips: trips);
      addTearDown(page.dispose);
      var changes = 0;
      page.addListener(() => changes++);
      expect(page.isFavorite, isFalse);
      page.toggleFavorite(language: 'ar');
      expect((page.isFavorite, changes), (true, 1));
      expect(favorites.all.single.title, 'غدامس');
      expect(favorites.all.single.type, 'destination');
      page.toggleFavorite(language: 'ar');
      expect(page.isFavorite, isFalse);
    });

    test('is read again by a pull', () async {
      final home = FakeHomeRepository()
        ..storedOffers = ApiResult.success([
          offer('other'),
          offer('ghadames', price: 750),
        ]);
      final page = OfferViewModel(package, trips: trips, home: home);
      addTearDown(page.dispose);
      expect(await page.refresh(), isTrue);
      expect(page.package.pricePerPerson, 750);
      home.storedOffers = ApiResult.failure('offline');
      expect(await page.refresh(), isFalse);
      home.storedOffers = ApiResult.success([]);
      expect(await page.refresh(), isFalse);
      expect(page.package.pricePerPerson, 750);
    });

    test('is requested with an account only', () {
      final page = OfferViewModel(package, trips: trips);
      addTearDown(page.dispose);
      expect(page.isSignedIn, isTrue);
      trips.isSignedIn = false;
      expect(page.isSignedIn, isFalse);
    });
  });

  group('the last search', () {
    test('is offered again', () async {
      final flights = LastSearchViewModel.flight();
      expect(flights.isLoading, isTrue);
      await flights.load();
      expect((flights.isLoading, flights.last), (false, null));

      await FlightSearchHistory.saveDestination('BEN', 'Benghazi');
      await HotelSearchHistory.saveCity('Sabha');
      await flights.load();
      expect(flights.last, (code: 'BEN', city: 'Benghazi'));
      final hotels = LastSearchViewModel.hotel();
      await hotels.load();
      expect(hotels.last, 'Sabha');
    });
  });
}
