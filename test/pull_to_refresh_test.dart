import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/attractions/view_models/attractions_view_model.dart';
import 'package:scoutly/features/attractions/views/attractions_screen.dart';
import 'package:scoutly/features/car_rental/view_models/car_detail_view_model.dart';
import 'package:scoutly/features/car_rental/view_models/cars_view_model.dart';
import 'package:scoutly/features/car_rental/views/car_detail_screen.dart';
import 'package:scoutly/features/car_rental/views/car_rental_screen.dart';
import 'package:scoutly/features/car_rental/views/widgets/car_card.dart';
import 'package:scoutly/features/chatbot/view_models/chat_history_view_model.dart';
import 'package:scoutly/features/chatbot/views/chat_history_screen.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/favorites/views/favorites_screen.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_details_view_model.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_results_view_model.dart';
import 'package:scoutly/features/flight_booking/views/flight_details_screen.dart';
import 'package:scoutly/features/flight_booking/views/flight_results_screen.dart';
import 'package:scoutly/features/home/data/home_repository.dart';
import 'package:scoutly/features/home/view_models/flight_card_view_model.dart';
import 'package:scoutly/features/home/view_models/home_view_model.dart';
import 'package:scoutly/features/home/view_models/offers_view_model.dart';
import 'package:scoutly/features/home/views/home_screen.dart';
import 'package:scoutly/features/home/views/packages_list_screen.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_detail_view_model.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_results_view_model.dart';
import 'package:scoutly/features/hotel_booking/views/hotel_detail_screen.dart';
import 'package:scoutly/features/hotel_booking/views/hotel_results_screen.dart';
import 'package:scoutly/features/nearby/view_models/nearby_view_model.dart';
import 'package:scoutly/features/nearby/views/nearby_screen.dart';
import 'package:scoutly/features/nearby/views/widgets/nearby_place_card.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/features/notifications/views/notifications_screen.dart';
import 'package:scoutly/features/profile/view_models/profile_view_model.dart';
import 'package:scoutly/features/profile/views/currency_screen.dart';
import 'package:scoutly/features/profile/views/profile_screen.dart';
import 'package:scoutly/features/requests/views/my_trip_requests_screen.dart';
import 'package:scoutly/features/requests/views/passport_screen.dart';
import 'package:scoutly/features/transfers/view_models/taxi_ride_view_model.dart';
import 'package:scoutly/features/transfers/views/taxi_ride_screen.dart';
import 'package:scoutly/features/trips/data/saved_plans_store.dart';
import 'package:scoutly/features/trips/view_models/itinerary_view_model.dart';
import 'package:scoutly/features/trips/view_models/my_trips_view_model.dart';
import 'package:scoutly/features/trips/view_models/offer_view_model.dart';
import 'package:scoutly/features/trips/view_models/saved_plans_view_model.dart';
import 'package:scoutly/features/trips/view_models/trip_details_view_model.dart';
import 'package:scoutly/features/trips/views/itinerary_screen.dart';
import 'package:scoutly/features/trips/views/my_trips_screen.dart';
import 'package:scoutly/features/trips/views/package_detail_screen.dart';
import 'package:scoutly/features/trips/views/saved_plans_screen.dart';
import 'package:scoutly/features/trips/views/trip_details_screen.dart';
import 'package:scoutly/features/visa/view_models/visa_view_model.dart';
import 'package:scoutly/features/visa/views/visa_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/l10n/app_localizations_en.dart';
import 'package:scoutly/models/car_search.dart';
import 'package:scoutly/models/travel_package_model.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attractions/fakes.dart' as attractions;
import 'car_rental/fakes.dart' as cars;
import 'chatbot/fakes.dart' as chats;
import 'flight_booking/fakes.dart' as flights;
import 'home/fakes.dart' as home;
import 'home/locations.dart';
import 'hotel_booking/fakes.dart' as hotels;
import 'nearby/fakes.dart' as nearby;
import 'profile/fakes.dart' as profile;
import 'pull.dart';
import 'transfers/fakes.dart' as transfers;
import 'trips/fakes.dart' as trips;
import 'visa/fakes.dart' as visas;

/// Pages that a pull does not refresh, and why.
const _without = {
  'has nothing to read again': [
    'attractions/views/attraction_detail_screen.dart',
    'onboarding/views/onboarding_screen.dart',
    'profile/views/language_screen.dart',
    'profile/views/notification_settings_screen.dart',
    'profile/views/terms_screen.dart',
    'profile/views/travel_preferences_screen.dart',
    'splash/views/splash_screen.dart',
  ],
  'is a form or a search the customer fills in': [
    'auth/views/confirm_email_screen.dart',
    'auth/views/forgot_password_screen.dart',
    'auth/views/login_screen.dart',
    'auth/views/register_screen.dart',
    'auth/views/verify_screen.dart',
    'car_rental/views/car_search_screen.dart',
    'flight_booking/views/flight_search_screen.dart',
    'hotel_booking/views/hotel_search_screen.dart',
    'profile/views/change_password_screen.dart',
    'profile/views/edit_profile_screen.dart',
    'requests/views/passport_form_screen.dart',
    'requests/views/trip_request_screen.dart',
    'transfers/views/transfers_screen.dart',
    'trips/views/plan_trip_screen.dart',
    'trips/views/search_flights_screen.dart',
    'trips/views/search_hotels_screen.dart',
    'visa/views/visa_apply_screen.dart',
  ],
  'takes a booking or a payment': [
    'car_rental/views/car_booking_screen.dart',
    'chatbot/views/package_checkout_screen.dart',
    'flight_booking/views/flight_review_pay_screen.dart',
    'hotel_booking/views/hotel_booking_screen.dart',
    'payment/views/hosted_payment_screen.dart',
    'payment/views/native_payment_screen.dart',
    'payment/views/payment_method_screen.dart',
    'payment/views/payment_wait_screen.dart',
    'payment/views/simulated_payment_screen.dart',
  ],
  'confirms what was just booked': [
    'car_rental/views/car_booking_confirmed_screen.dart',
    'chatbot/views/package_confirmed_screen.dart',
    'flight_booking/views/flight_confirmation_screen.dart',
    'hotel_booking/views/hotel_booking_confirmed_screen.dart',
    'transfers/views/taxi_booking_confirmed_screen.dart',
  ],
  'is moved by the finger': [
    'chatbot/views/chatbot_screen.dart',
    'nearby/views/places_map_screen.dart',
  ],
};

/// Pages whose list is a widget of its own.
const _inWidget = {
  'attractions/views/attractions_screen.dart':
      'attractions/views/widgets/attraction_results.dart',
};

/// The server for the pages that read from it directly.
class _Server implements HttpClientAdapter {
  final calls = <String>[];
  bool isDown = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options.path);
    final answer = isDown
        ? {'message': 'down'}
        : {
            for (final list in [
              'favorites',
              'notifications',
              'price_alerts',
              'requests',
              'rates',
            ])
              list: <Object>[],
            'base': 'USD',
            'fetched_at': '2026-11-01T12:00:00Z',
          };
    return ResponseBody.fromString(jsonEncode(answer), isDown ? 503 : 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        });
  }

  @override
  void close({bool force = false}) {}
}

/// A page as the customer has it open, and how often it asked for its data.
typedef _Open = ({
  Widget page,
  Object? arguments,
  int Function() reads,
  VoidCallback fail,

  /// Where the finger goes down; null for the middle of the page.
  Offset? from,
});

void main() {
  test('every page can be pulled down, or says here why not', () {
    final pages = {
      for (final file in Directory('lib/features').listSync(recursive: true))
        if (file is File &&
            RegExp(r'/views/\w+_(screen|tabs?)\.dart$').hasMatch(file.path))
          file.path.substring('lib/features/'.length),
    };
    final without = {for (final group in _without.values) ...group};
    expect(without.difference(pages), isEmpty, reason: 'pages that are gone');
    final pulled = RegExp(r'(ScoutlyRefreshIndicator|RequestList)(<\w+>)?\(');
    for (final page in pages) {
      final code =
          File('lib/features/${_inWidget[page] ?? page}').readAsStringSync();
      expect(pulled.hasMatch(code), !without.contains(page), reason: page);
    }
  });

  test('every page shows the same animation while it reads', () {
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.endsWith('scoutly_refresh_indicator.dart')) continue;
      expect(file.readAsStringSync(),
          isNot(contains(RegExp(r'(?<!Scoutly)RefreshIndicator[.(]'))),
          reason: file.path);
    }
  });

  final en = AppLocalizationsEn();
  late _Server server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    server = _Server();
    ApiClient.instance.httpClientAdapterForTesting = server;
    Session.instance.user = const UserModel(
        id: 7, name: 'Aya', email: 'aya@example.com', phone: '');
  });
  tearDown(() {
    Session.instance.user = null;
    FavoritesStore.instance.clear();
    NotificationsStore.instance.clear();
  });

  _Open page(Widget page, int Function() reads, VoidCallback fail,
          {Object? arguments, Offset? from}) =>
      (
        page: page,
        arguments: arguments,
        reads: reads,
        fail: fail,
        from: from,
      );

  /// A page that has no fake of its own.
  _Open served(Widget screen, String path) => page(
        screen,
        () => server.calls.where((call) => call == path).length,
        () => server.isDown = true,
      );

  final offline = ApiResult<Never>.failure('offline');
  Never refuse() => throw Exception('no connection');

  final pages = <String, _Open Function()>{
    'home': () {
      final fake = home.FakeHomeRepository()
        ..storedOffers = ApiResult.success([home.offer('a')]);
      return page(
        HomeScreen(
          create: () => HomeViewModel(home: fake),
          createFlightCard: () => FlightCardViewModel(
              home: const HomeRepository(location: NoLocation())),
        ),
        () => fake.calls.where((call) => call == 'offers').length,
        () => fake.storedOffers = ApiResult.failure('offline'),
      );
    },
    'offers': () {
      final fake = home.FakeHomeRepository()
        ..storedOffers = ApiResult.success([home.offer('a')]);
      return page(
        PackagesListScreen(
          args: PackagesListArgs(
              kind: PackagesListKind.deals, packages: [home.offer('a')]),
          create: (args) => OffersViewModel(args, home: fake),
        ),
        () => fake.calls.length,
        () => fake.storedOffers = ApiResult.failure('offline'),
      );
    },
    for (final (name, itinerary) in [
      ('an offer', const <Object>[]),
      (
        'an offer with a day plan',
        const [
          {'day': 1, 'time': '09:00', 'name': 'Old town'}
        ]
      ),
    ])
      name: () {
        final offer = TravelPackage.fromJson({
          'id': 'ghadames',
          'title': 'Ghadames',
          'location': 'Ghadames',
          'country': 'Libya',
          'itinerary': itinerary,
        });
        final fake = home.FakeHomeRepository()
          ..storedOffers = ApiResult.success([offer]);
        return page(
          PackageDetailScreen(
            package: offer,
            create: (package) => OfferViewModel(package,
                trips: trips.FakeTripsRepository(), home: fake),
          ),
          () => fake.calls.length,
          () => fake.storedOffers = ApiResult.failure('offline'),
        );
      },
    for (final (name, places) in [
      ('nearby', 1),
      ('nearby without places', 0),
    ])
      name: () {
        final fake = nearby.FakeNearbyRepository();
        if (places == 0) {
          fake.onPlaces = (_) async => ApiResult.success(const []);
        }
        return page(
          NearbyScreen(create: () => NearbyViewModel(nearby: fake)),
          () => fake.calls.where((call) => call == 'position').length,
          () => fake.onPlaces = (_) async => ApiResult.failure('offline'),
        );
      },
    for (final (name, ids) in [
      ('landmarks', ['cyrene']),
      ('no landmarks', <String>[]),
    ])
      name: () {
        final fake = attractions.FakeAttractionsRepository()
          ..storedFeatured = [for (final id in ids) attractions.landmark(id)];
        return page(
          AttractionsScreen(create: () => AttractionsViewModel(places: fake)),
          () => fake.featuredReads,
          () => fake.storedFeatured = null,
        );
      },
    for (final (name, found) in [('flights', true), ('no flights', false)])
      name: () {
        final fake = flights.FakeFlightsRepository()
          ..onSearch = (_) async =>
              (flights: [if (found) flights.flight('90')], isPartial: false);
        return page(
          FlightResultsScreen(
            search: flights.search(),
            create: (search) => FlightResultsViewModel(search, flights: fake),
          ),
          () => fake.calls.where((call) => call.startsWith('search')).length,
          () => fake.onSearch = (_) => refuse(),
        );
      },
    'a flight': () {
      final fake = flights.FakeFlightBookingRepository();
      return page(
        FlightDetailsScreen(
          choice: (flight: flights.flight('81'), search: flights.search()),
          create: (choice) => FlightDetailsViewModel(choice, bookings: fake),
        ),
        () => fake.calls.where((call) => call.startsWith('seats')).length,
        () => fake.onSeats = () async => ApiResult.failure('offline'),
      );
    },
    'a hotel': () {
      final fake = hotels.FakeHotelsRepository();
      return page(
        HotelDetailScreen(
            create: (choice) => HotelDetailViewModel(choice, hotels: fake)),
        () => fake.calls.length,
        () => fake.onReviews = ApiResult.failure('offline'),
        arguments: (hotel: hotels.hotel('1'), params: hotels.stay()),
      );
    },
    'cars': () {
      final fake = cars.FakeCarsRepository();
      return page(
        CarRentalScreen(create: () => CarsViewModel(cars: fake)),
        () => fake.calls.where((call) => call.startsWith('near')).length,
        () => fake.onNear = (_) => refuse(),
      );
    },
    'a car': () {
      final fake = cars.FakeCarsRepository()
        ..onNear = (_) async => [cars.car('1')];
      return page(
        CarDetailScreen(
            create: (choice) => CarDetailViewModel(choice, cars: fake)),
        () => fake.calls.length,
        () => fake.onNear = (_) => refuse(),
        arguments: (car: cars.car('1'), params: CarSearchParams.initial()),
      );
    },
    for (final (name, booked) in [('my trips', true), ('no trips', false)])
      name: () {
        final fake = trips.FakeTripsRepository();
        if (booked) fake.storedBookings = [trips.booking()];
        return page(
          MyTripsScreen(create: () => MyTripsViewModel(trips: fake)),
          () => fake.calls.where((call) => call == 'bookings').length,
          () => fake.failing.add('bookings'),
        );
      },
    for (final (name, booked) in [
      ('the itinerary', true),
      ('an empty itinerary', false),
    ])
      name: () {
        final fake = trips.FakeTripsRepository();
        if (booked) fake.storedBookings = [trips.booking()];
        return page(
          ItineraryScreen(create: () => ItineraryViewModel(trips: fake)),
          () => fake.calls.where((call) => call == 'bookings').length,
          () => fake.failing.addAll(['flights', 'bookings', 'transfers']),
        );
      },
    'a booked flight': () {
      final fake = trips.FakeTripsRepository()
        ..storedFlights = [trips.flight()];
      return page(
        TripDetailsScreen(
          trip: trips.flight(),
          create: (trip) => TripDetailsViewModel(trip, trips: fake),
        ),
        () => fake.calls.where((call) => call == 'flights').length,
        () => fake.failing.add('flights'),
      );
    },
    'a ride': () {
      final ride = transfers.ride({
        'pickup_location': 'Misrata',
        'dropoff_location': 'Tripoli',
        'pickup_time': '2035-01-01T10:00:00',
      });
      final fake = trips.FakeTripsRepository()..storedTransfers = [ride];
      return page(
        TaxiRideScreen(
          ride: ride,
          showMapTiles: false,
          create: (ride) => TaxiRideViewModel(ride, trips: fake),
        ),
        () => fake.calls.where((call) => call == 'transfers').length,
        () => fake.failing.add('transfers'),
        // The sheet over the map.
        from: const Offset(300, 600),
      );
    },
    for (final (name, applied) in [('visas', true), ('no visas', false)])
      name: () {
        final fake = visas.FakeVisas([if (applied) visas.visa()]);
        return page(
          VisaScreen(create: () => VisaViewModel(visas: fake)),
          () => fake.calls.where((call) => call == 'mine').length,
          () => fake.list = offline,
        );
      },
    'the profile': () {
      final fake = profile.FakeProfileRepository();
      return page(
        ProfileScreen(create: () => ProfileViewModel(profile: fake)),
        () => fake.calls.where((call) => call == 'account').length,
        () => fake.fails = true,
      );
    },
    'saved places': () => served(const FavoritesScreen(), '/favorites'),
    'notifications': () =>
        served(const NotificationsScreen(), '/notifications'),
    'currencies': () => served(const CurrencyScreen(), '/exchange-rates'),
    'requested trips': () =>
        served(const MyTripRequestsScreen(), '/trip-requests'),
    'passport requests': () =>
        served(const PassportScreen(), '/passport-requests'),
  };

  Future<void> show(WidgetTester tester, _Open open) async {
    tester.view.physicalSize = const Size(800, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        settings: RouteSettings(arguments: open.arguments),
        builder: (_) => open.page,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  for (final MapEntry(key: name, value: create) in pages.entries) {
    testWidgets('a pull reads $name again', (tester) async {
      final open = create();
      await show(tester, open);
      final before = open.reads();
      await pullDown(tester, from: open.from);
      expect(open.reads(), before + 1);
      expect(find.text(en.refreshFailed), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  group('a pull after the location was turned on', () {
    testWidgets('shows the places nearby', (tester) async {
      final fake = nearby.FakeNearbyRepository();
      final here = fake.here;
      fake.here = null;
      await show(
        tester,
        page(NearbyScreen(create: () => NearbyViewModel(nearby: fake)), () => 0,
            () {}),
      );
      expect(find.text(en.nearbyLocationPermissionDenied), findsOneWidget);
      await pullDown(tester);
      expect(find.text(en.nearbyLocationPermissionDenied), findsOneWidget,
          reason: 'it is still off');

      fake.here = here;
      await pullDown(tester);
      expect(find.text(en.nearbyLocationPermissionDenied), findsNothing);
      expect(find.byType(NearbyPlaceCard), findsWidgets);
    });

    testWidgets('shows the cars of the city', (tester) async {
      final fake = cars.FakeCarsRepository()
        ..locationError = CurrentLocationError.permissionDenied;
      await show(
        tester,
        page(CarRentalScreen(create: () => CarsViewModel(cars: fake)), () => 0,
            () {}),
      );
      expect(find.byType(CarCard), findsNothing);

      fake.locationError = null;
      await pullDown(tester);
      expect(fake.calls, ['place', 'place', 'near Tripoli 32.9']);
      expect(find.byType(CarCard), findsOneWidget);
    });
  });

  testWidgets('a pull reads the found hotels again', (tester) async {
    final fake = hotels.FakeHotelsRepository();
    final results = HotelResultsViewModel(hotels: fake);
    addTearDown(results.dispose);
    await results.search(hotels.stay());
    final open = page(const HotelResultsScreen(), () => fake.calls.length,
        () => fake.onSearch = (_) => refuse(),
        arguments: results);
    await show(tester, open);
    await pullDown(tester);
    expect(fake.calls, hasLength(2));
  });

  testWidgets('a ride stays when a pull has no answer', (tester) async {
    final open = pages['a ride']!();
    await show(tester, open);
    open.fail();
    await pullDown(tester, from: open.from);
    expect(find.text(en.refreshFailed), findsOneWidget);
    expect(find.byKey(const ValueKey('taxi-ride-status')), findsOneWidget);
  });

  testWidgets('kept talks stay when a pull cannot read them', (tester) async {
    final talks = chats.FakeChatHistoryStore();
    await show(
      tester,
      page(
          ChatHistoryScreen(create: () => ChatHistoryViewModel(history: talks)),
          () => 0,
          () {}),
    );
    expect(find.text(en.noChatHistory), findsOneWidget);
    talks.isBroken = true;
    await pullDown(tester);
    expect(find.text(en.refreshFailed), findsOneWidget);
    expect(find.text(en.noChatHistory), findsOneWidget);
  });

  testWidgets('a pull reads the kept plans again', (tester) async {
    final kept = SavedPlansStore();
    await show(
      tester,
      page(SavedPlansScreen(create: () => SavedPlansViewModel(store: kept)),
          () => 0, () {}),
    );
    var readings = 0;
    kept.addListener(() => readings++);
    await pullDown(tester);
    expect(readings, 1);
    expect(find.text(en.savedPlansEmpty), findsOneWidget);
  });

  // The nearby page and the seats of a flight tell in the page itself what is
  // missing.
  for (final name in [
    'home',
    'offers',
    'an offer',
    'landmarks',
    'flights',
    'a hotel',
    'cars',
    'a car',
    'my trips',
    'the itinerary',
    'a booked flight',
    'visas',
    'the profile',
    'saved places',
    'notifications',
    'currencies',
    'requested trips',
  ]) {
    testWidgets('$name stays when a pull has no answer', (tester) async {
      final open = pages[name]!();
      await show(tester, open);
      final texts = [
        for (final text in tester.widgetList<Text>(find.byType(Text)))
          text.data,
      ];
      open.fail();
      await pullDown(tester, from: open.from);
      expect(find.text(en.refreshFailed), findsOneWidget);
      expect([
        for (final text in tester.widgetList<Text>(find.byType(Text)))
          if (text.data != en.refreshFailed) text.data,
      ], texts);
      expect(tester.takeException(), isNull);
    });
  }
}
