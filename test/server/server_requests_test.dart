import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/data/exchange_rates_repository.dart';
import 'package:scoutly/core/data/push_tokens_repository.dart';
import 'package:scoutly/core/data/reviews_repository.dart';
import 'package:scoutly/core/data/road_routes_repository.dart';
import 'package:scoutly/core/data/user_settings_repository.dart';
import 'package:scoutly/core/booking/booking_repository.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/kept_payments.dart';
import 'package:scoutly/features/admin/data/admin_catalog_repository.dart';
import 'package:scoutly/features/admin/data/admin_dashboard_repository.dart';
import 'package:scoutly/features/admin/data/admin_partners_repository.dart';
import 'package:scoutly/features/admin/data/announcements_repository.dart';
import 'package:scoutly/features/admin/data/exchange_rate_repository.dart';
import 'package:scoutly/features/admin/data/partner_repository.dart';
import 'package:scoutly/features/attractions/data/attraction_search.dart';
import 'package:scoutly/features/attractions/data/attractions_repository.dart';
import 'package:scoutly/features/auth/data/auth_repository.dart';
import 'package:scoutly/features/car_rental/data/cars_repository.dart';
import 'package:scoutly/features/chatbot/data/chat_repository.dart';
import 'package:scoutly/features/chatbot/data/package_repository.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/flight_booking/data/flight_booking_repository.dart';
import 'package:scoutly/features/flight_booking/data/flights_repository.dart';
import 'package:scoutly/features/home/data/home_repository.dart';
import 'package:scoutly/features/hotel_booking/data/hotels_repository.dart';
import 'package:scoutly/features/nearby/data/nearby_repository.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/features/payment/data/payments_repository.dart';
import 'package:scoutly/features/price_alerts/data/price_alerts_store.dart';
import 'package:scoutly/features/profile/data/profile_repository.dart';
import 'package:scoutly/features/requests/data/passport_requests_repository.dart';
import 'package:scoutly/features/requests/data/trip_requests_repository.dart';
import 'package:scoutly/features/splash/data/startup_repository.dart';
import 'package:scoutly/features/transfers/data/transfers_repository.dart';
import 'package:scoutly/features/trips/data/trip_plan_repository.dart';
import 'package:scoutly/features/trips/data/trips_repository.dart';
import 'package:scoutly/features/visa/data/visa_repository.dart';
import 'package:scoutly/global_widgets/locale_controller.dart';
import 'package:scoutly/models/announcement_model.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/favorite_place.dart';
import 'package:scoutly/models/flight_booking_model.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/flight_search.dart';
import 'package:scoutly/models/hotel_search.dart';
import 'package:scoutly/models/package_booking.dart';
import 'package:scoutly/models/partner_dashboard_model.dart';
import 'package:scoutly/models/passport_profile.dart';
import 'package:scoutly/models/sign_up_details.dart';
import 'package:scoutly/models/transfer_model.dart';
import 'package:scoutly/models/travel_package_model.dart';
import 'package:scoutly/models/travel_package_proposal.dart';
import 'package:scoutly/models/travel_preferences.dart';
import 'package:scoutly/models/trip_model.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:scoutly/models/visa_application.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every request the app sends, with what the caller gets for an answer, for
/// a server error and for an answer without the expected data. The expected
/// text is in test/fixtures/server_requests.txt; after a wanted change run
/// `flutter test test/server --update-goldens` and read its diff.
final _calls = <String, Future<Object?> Function()>{
  // Administrator
  'admin offers': () => const AdminCatalogRepository().offers(),
  'admin offer added': () => const AdminCatalogRepository().saveOffer(_offer),
  'admin offer changed': () =>
      const AdminCatalogRepository().saveOffer(_offer, id: '7'),
  'admin offer deleted': () => const AdminCatalogRepository().deleteOffer('7'),
  'admin flights to link': () => const AdminCatalogRepository().flights(),
  'admin monuments': () => const AdminCatalogRepository().monuments(),
  'admin monument added': () =>
      const AdminCatalogRepository().saveMonument(_monument),
  'admin monument changed': () =>
      const AdminCatalogRepository().saveMonument(_monument, id: '3'),
  'admin monument deleted': () =>
      const AdminCatalogRepository().deleteMonument('3'),
  'admin overview': () => const AdminDashboardRepository().overview(),
  'admin pending requests': () =>
      const AdminDashboardRepository().pendingRequests(),
  'admin popularity': () => const AdminDashboardRepository().popularity(),
  'admin reservations': () => const AdminDashboardRepository().reservations(),
  'admin customers': () => const AdminDashboardRepository().customers(),
  'admin partners': () => const AdminPartnersRepository().all(),
  'admin old attraction partners': () =>
      const AdminPartnersRepository().legacyAttractions(),
  'admin partner added': () => const AdminPartnersRepository()
      .add(name: 'Sahara', email: 's@example.com', serviceType: 'car'),
  'admin partner disabled': () => const AdminPartnersRepository().disable(4),
  'admin partner activated': () => const AdminPartnersRepository().activate(4),
  'admin partner retired': () => const AdminPartnersRepository().retire(4, [
        {'listing_id': 1, 'action': 'omit'}
      ]),
  'admin announcements': () => const AnnouncementsRepository().all(),
  'admin announcement added': () =>
      const AnnouncementsRepository().save(_announcement('')),
  'admin announcement changed': () =>
      const AnnouncementsRepository().save(_announcement('9')),
  'admin announcement deleted': () =>
      const AnnouncementsRepository().delete('9'),
  'admin announcement picture': () =>
      const AnnouncementsRepository().uploadPicture(_photo),
  'admin dinar rate': () => const ExchangeRateRepository().save(5.25),

  // Partner
  'partner overview': () => const PartnerRepository().dashboard(),
  'partner listings': () => const PartnerRepository().listings(),
  'partner reservations': () => const PartnerRepository().reservations(),
  'partner customers': () => const PartnerRepository().customers(),
  'partner listing added': () => const PartnerRepository().save(_listing(null)),
  'partner listing changed': () => const PartnerRepository().save(_listing(12)),
  'partner listing hidden': () =>
      const PartnerRepository().setActive(_listing(12), false),
  'partner hotel photo': () => const PartnerRepository()
      .uploadHotelPhoto(bytes: _bytes, filename: 'room.jpg'),
  'partner car photo': () => const PartnerRepository()
      .uploadCarPhoto(bytes: _bytes, filename: 'car.png'),
  'partner airports': () => const PartnerRepository().airports(' tip '),
  'partner driver': () => const PartnerRepository().driver(5),
  'partner driver assigned': () => const PartnerRepository().assignDriver(5,
      name: 'Ali', phone: '091', plate: '5-12', color: 'white', photoUrl: ''),

  // Places
  'landmarks of a city': () => const AttractionsRepository().search(
      const AttractionSearch(city: 'Tripoli', language: 'ar'),
      category: 'all',
      offset: 0,
      limit: 40),
  'landmarks around a place': () => const AttractionsRepository().search(
      const AttractionSearch(
          city: 'Khoms',
          country: 'LY',
          latitude: 32.6,
          longitude: 14.3,
          south: 1,
          west: 2,
          north: 3,
          east: 4,
          placeId: 'p1',
          query: 'Leptis'),
      category: 'museum',
      offset: 40,
      limit: 20),
  'landmark suggestions': () => const AttractionsRepository()
      .suggestions(' Lep ', language: 'en', latitude: 32.5, longitude: 14.2),
  'landmarks of all cities': () => const AttractionsRepository().featured(),
  'landmark visited': () => const AttractionsRepository().recordVisit('a/1'),
  'places nearby': () => const NearbyRepository()
      .places('restaurant', latitude: 32.1, longitude: 20.2, language: 'ar_LY'),
  'landmarks on the map': () => const NearbyRepository().landmarksIn(
      (south: 1, west: 2, north: 3, east: 4, zoom: 12.6),
      language: 'ar'),

  // Account
  'sign in': () =>
      const AuthRepository().signIn(email: 'a@example.com', password: 'secret'),
  'sign-up code asked': () =>
      const AuthRepository().sendSignUpCode('a@example.com', username: 'aya'),
  'register': () => const AuthRepository().register(
      SignUpDetails(
          name: 'Aya',
          email: 'a@example.com',
          phone: '091',
          password: 'secret',
          username: 'aya',
          photo: _photo),
      code: '1234'),
  'reset code asked': () =>
      const AuthRepository().sendResetCode('a@example.com'),
  'reset code checked': () => const AuthRepository()
      .verifyResetCode(email: 'a@example.com', code: '1234'),
  'password reset': () => const AuthRepository()
      .resetPassword(email: 'a@example.com', code: '1234', newPassword: 'new'),
  'sign out': () => const AuthRepository().signOut(),
  'session restored': () => const StartupRepository().restoreSession(),
  'account read again': () => const ProfileRepository().readAccount(),
  'profile changed': () => const ProfileRepository()
      .update(name: 'Aya', phone: '092', username: 'aya', photo: _photo),
  'password changed': () =>
      const ProfileRepository().changePassword(current: 'a', newPassword: 'b'),
  'passport': () => const ProfileRepository().passport(),
  'passport photo': () => const ProfileRepository().passportPhoto(),
  'passport saved': () => const ProfileRepository().savePassport(
      const PassportProfile(
          fullName: ' Aya Salem ',
          dateOfBirth: '1990-01-02',
          gender: 'f',
          nationality: 'Libyan',
          passportNumber: 'AB123',
          issuingCountry: 'ly',
          passportExpiry: '2030-01-01',
          hasImage: false),
      photo: _photo),
  'passport deleted': () => const ProfileRepository().deletePassport(),
  'travel preferences': () => const ProfileRepository().travelPreferences(),
  'travel preferences saved': () => const ProfileRepository()
      .saveTravelPreferences(const TravelPreferences(interests: ['history'])),
  'favorites': () => FavoritesStore.instance.load(),
  'favorite added and removed': () async {
    final place = FavoritePlace.fromJson(const {
      'id': 'f1',
      'type': 'hotel',
      'title': 'Grand',
      'added_at': '2026-01-01T00:00:00.000Z',
    });
    await FavoritesStore.instance.toggle(place);
    await FavoritesStore.instance.toggle(place);
    return FavoritesStore.instance.all.length;
  },
  'price alerts': () => PriceAlertsStore.instance.load(),
  'price alert added and removed': () async {
    final store = PriceAlertsStore.instance;
    final day = DateTime(2027, 3, 4);
    await store.track(
        originCode: 'MJI',
        destinationCode: 'TUN',
        departureDate: day,
        priceUsd: 120);
    await store.untrack('MJI', 'TUN', day);
    return store.all.length;
  },
  'notifications': () async {
    await NotificationsStore.instance.load();
    return NotificationsStore.instance.all.length;
  },
  'notification read, then all': () async {
    final store = NotificationsStore.instance;
    await store.load();
    if (store.all.isEmpty) return null;
    await store.markRead(store.all.first.id);
    await store.markAllRead();
    return store.unreadCount;
  },

  // Requests and visas
  'passport requests': () => const PassportRequestsRepository().mine(),
  'passport request sent': () => const PassportRequestsRepository().send(
      fullName: 'Aya',
      nationality: 'Libyan',
      passportNumber: 'AB123',
      dateOfBirth: DateTime(1990, 1, 2),
      passportExpiry: DateTime(2030),
      photo: _photo),
  'admin passport requests': () =>
      const PassportRequestsRepository().forAdmin(),
  'admin passport request photo': () =>
      const PassportRequestsRepository().photo(6),
  'admin passport request approved': () =>
      const PassportRequestsRepository().review(6, approve: true),
  'admin passport request refused': () => const PassportRequestsRepository()
      .review(6, approve: false, note: 'blurred'),
  'trip requests': () => const TripRequestsRepository().mine(),
  'trip request sent': () => const TripRequestsRepository().send(
      offerId: '7',
      startDate: DateTime(2027, 5, 6),
      travelers: 3,
      phone: '091',
      note: 'window'),
  'trip request paid': () =>
      const TripRequestsRepository().settle(8, attemptId: 31),
  'trip request checked': () => const TripRequestsRepository().settle(8),
  'admin trip requests': () => const TripRequestsRepository().forAdmin(),
  'admin trip request approved': () =>
      const TripRequestsRepository().review(8, approve: true),
  'admin trip request refused': () =>
      const TripRequestsRepository().review(8, approve: false),
  'visas': () => const VisaRepository().mine(),
  'visa asked for': () => const VisaRepository().apply(VisaApplicationRequest(
      fullName: 'Aya',
      nationality: 'Tunisian',
      dateOfBirth: DateTime(1990, 1, 2),
      passportNumber: 'ab123',
      passportExpiry: DateTime(2030),
      email: 'a@example.com',
      phone: '091',
      arrivalDate: DateTime(2027, 2, 3),
      stayDays: 10)),
  'visa document': () =>
      const VisaRepository().document('//visa/applications/2/document'),
  'admin visas': () => const VisaRepository().forAdmin(),
  'admin visa sent to the ministry': () =>
      const VisaRepository().sendToMinistry(2, reference: ' M-1 '),
  'admin visa approved': () => const VisaRepository().approve(2),
  'admin visa approved with a document': () => const VisaRepository().approve(2,
      visaNumber: ' V9 ',
      document: XFile.fromData(_bytes, name: 'visa.pdf', path: 'visa.pdf')),
  'admin visa refused': () =>
      const VisaRepository().reject(2, note: 'incomplete'),

  // Trips and bookings
  'flight search': () => _flights(_search()),
  'flight search both ways': () =>
      _flights(_search(returnDate: DateTime(2027, 3, 14))),
  'flight search in any month': () =>
      _flights(_search(months: [DateTime(2027, 5), DateTime(2027, 4)])),
  'airports': () => const FlightsRepository().airports('tip'),
  'home airports': () async {
    final found = await const HomeRepository().findAirports('');
    return found.airports.length;
  },
  'seats of a flight': () => const FlightBookingRepository().seatMap('fl1'),
  'flight time free': () =>
      const FlightBookingRepository().isFree(_flight, returnDate: _later),
  'flight seats held': () =>
      const FlightBookingRepository().hold('fl1', ['1A', '1B']),
  'flight seats released': () => const FlightBookingRepository().release('fl1'),
  'flight passport': () => const FlightBookingRepository().passport(),
  'flight booked': () => const FlightBookingRepository().confirm(
      FlightBookingDraft(
          flight: _flight,
          passengerCount: 1,
          seatClass: 'economy',
          seats: const ['1A'],
          returnDate: _later,
          totalPrice: 140,
          currencyCode: 'eur',
          extras: const ['bag'],
          paymentAttemptId: 31)),
  'hotel search': () => _hotels(HotelSearchParams(
      city: 'Tripoli',
      checkIn: DateTime(2027, 1, 2),
      checkOut: DateTime(2027, 1, 5))),
  'hotel search around a place': () => _hotels(
      HotelSearchParams(
          city: 'Tripoli',
          checkIn: DateTime(2027, 1, 2),
          checkOut: DateTime(2027, 1, 5),
          rooms: 2,
          guests: 3,
          destinationCode: 'TIP',
          countryCode: 'ly',
          placeId: 'p1',
          latitude: 32.8,
          longitude: 13.1),
      priceMin: 20,
      priceMax: 90),
  'hotels nearby': () => const HotelsRepository().near(32.88, 13.19),
  'hotel places': () =>
      const HotelsRepository().destinations(' tri ', language: 'ar_LY'),
  'hotel reviews': () => const HotelsRepository().reviews('h1'),
  'cars': () => const CarsRepository().near(const CarPlace(city: 'Tripoli')),
  'rides': () => const TransfersRepository().rides(
      from: 'Tripoli',
      to: 'Misrata',
      date: DateTime.parse('2027-01-02'),
      passengers: 2),
  'ride time free': () => const TransfersRepository().isFree(_ride),
  'ride booked': () => const TransfersRepository()
      .book(_ride, passengers: 2, reference: 'ZT-T-1', paymentAttemptId: 31),
  'booking time free': () => const BookingRepository().isFree(_booking),
  'booking made': () =>
      const BookingRepository().create(_booking, paymentAttemptId: 31),
  'my flights': () => const TripsRepository().flights(),
  'my bookings': () => const TripsRepository().bookings(),
  'my rides': () => const TripsRepository().transfers(),
  'flight cancelled': () => const TripsRepository().cancelFlight(_trip),
  'booking cancelled': () => const TripsRepository().cancelBooking(_booking),
  'day plan': () => const TripPlanRepository().plan(
      city: 'Ghadames',
      days: 3,
      preferences: const TravelPreferences(interests: ['food']),
      startDate: DateTime(2027, 2, 3)),
  'day plan preferences': () => const TripPlanRepository().savedPreferences(),

  // Home and Scoutly AI
  'offers': () => const HomeRepository().offers(),
  'announcements': () => const HomeRepository().announcements(),
  'home landmarks': () => const HomeRepository().monuments(),
  'chat': () async {
    final parts = <String>[];
    final result = await ChatRepository().ask('Ghadames',
        sessionId: '5', requestId: '6', language: 'ar', onText: parts.add);
    return result.isSuccess
        ? '${result.data!.text} $parts ${result.data!.package} '
            '${result.data!.plan}'
        : result;
  },
  'chat stopped': () => ChatRepository().cancel(sessionId: '5', requestId: '6'),
  'package prices': () => _package(const PackageRepository().quote(_proposal)),
  'package booked': () => _package(const PackageRepository().confirm(
      PackageBookingDraft(
          proposal: _proposal,
          flights: const [],
          charge: (amount: 120, currency: 'USD'),
          language: 'ar',
          attemptId: 31))),

  ..._shared,
};

/// What several features ask for.
final _shared = <String, Future<Object?> Function()>{
  'payment opened': () => const PaymentsRepository().open(
      amount: 140, currencyCode: 'usd', description: 'Trip', reference: 'r1'),
  'payment opened inside the app': () => const PaymentsRepository().open(
      amount: 140,
      currencyCode: 'lyd',
      description: 'Trip',
      reference: 'r1',
      method: 'sadad',
      isNative: true),
  'payment opened for a request': () => const PaymentsRepository().open(
      tripRequestId: 8,
      amount: 140,
      currencyCode: 'LYD',
      description: 'Trip',
      reference: 'r1',
      method: 'card'),
  'payment asked about': () => const PaymentsRepository().status('s/1'),
  'payment confirmed': () => const PaymentsRepository()
      .verify('s/1', paid: true, amount: 140, currencyCode: 'usd'),
  'payment methods': () async {
    final methods = await const PaymentsRepository().methods();
    return '${methods.length} live=${PaymentsRepository.live.value}';
  },
  'review sent': () => const ReviewsRepository()
      .send(itemId: 'h1', itemType: 'hotel', rating: 4, comment: 'Good'),
  'exchange rates': () async =>
      (await const ExchangeRatesRepository().all()).rates.keys.join(' '),
  'dinar rate': () => const ExchangeRatesRepository().dinarsPerDollar(),
  'road between points': () =>
      const RoadRoutesRepository().between([(32.1, 13.2), (32.3, 13.4)]),
  'phone gets messages': () => const PushTokensRepository().add('t1'),
  'phone gets no messages': () => const PushTokensRepository().remove('t1'),
  'settings': () => const UserSettingsRepository().read(),
  'settings saved': () =>
      const UserSettingsRepository().save({'currency': 'LYD'}),
};

void _signIn(UserModel? user) => Session.instance.user = user;

void _connect(HttpClientAdapter server) =>
    ApiClient.instance.httpClientAdapterForTesting = server;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final file = File('test/fixtures/server_requests.txt');
  final expected = file.existsSync() ? _sections(file.readAsStringSync()) : {};
  final seen = <String, String>{};

  for (final MapEntry(key: name, value: call) in _calls.entries) {
    test(name, () async {
      final text = await _record(call);
      seen[name] = text;
      if (!autoUpdateGoldenFiles) expect(text, expected[name]);
    });
  }

  tearDownAll(() {
    if (!autoUpdateGoldenFiles || seen.length < _calls.length) return;
    file.writeAsStringSync([
      for (final entry in seen.entries) '# ${entry.key}\n${entry.value}',
    ].join('\n'));
  });

  test('the fixture has no request that is not made any more', () {
    if (!autoUpdateGoldenFiles) expect(expected.keys, _calls.keys);
  });
}

Map<String, String> _sections(String text) => {
      for (final section in text.substring(2).split('\n# '))
        section.substring(0, section.indexOf('\n')):
            '${section.substring(section.indexOf('\n') + 1).trimRight()}\n',
    };

Future<String> _record(Future<Object?> Function() call) async {
  final text = StringBuffer();
  for (final mood in _Mood.values) {
    SharedPreferences.setMockInitialValues({
      'attraction_visitor_token_date':
          DateTime.now().toUtc().toIso8601String().substring(0, 10),
      'attraction_visitor_token': 'a' * 32,
    });
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'token'});
    await LocaleController.instance.setLocale(const Locale('ar'));
    FavoritesStore.instance.clear();
    PriceAlertsStore.instance.clear();
    NotificationsStore.instance.clear();
    KeptPayments.instance
      ..clear()
      ..paid('trip', 31);
    final server = _Server(mood);
    _connect(server);
    _signIn(UserModel.fromJson(_user));
    String outcome;
    try {
      outcome = _describe(await call());
    } catch (error) {
      outcome = 'throws ${error.runtimeType}';
    }
    if (mood == _Mood.answers) {
      server.sent.forEach(text.writeln);
      if (!KeptPayments.instance.holds(31)) text.writeln('uses the payment');
    }
    text.writeln('${mood.label}: ${_stable(outcome)}');
  }
  return text.toString();
}

/// Without what depends on the time of the test.
String _stable(String text) => text
    .replaceAll(RegExp(r'\b\d{13}\b'), 'NOW')
    .replaceAll(RegExp(r'"created_at":"[^"]*"'), '"created_at":"NOW"');

String _describe(Object? value) => switch (value) {
      final ApiResult<Object?> result => result.isSuccess
          ? 'success ${_describe(result.data)}'
          : 'failure ${result.errorMessage}',
      final Uint8List bytes => '${bytes.length} bytes',
      final Iterable<Object?> all => '[${all.map(_describe).join(', ')}]',
      null || String() || num() || bool() || Record() => '$value',
      Map() => jsonEncode(value),
      _ => _describeModel(value),
    };

String _describeModel(Object value) {
  try {
    return '${value.runtimeType}${jsonEncode((value as dynamic).toJson())}';
  } catch (_) {
    return '${value.runtimeType}';
  }
}

enum _Mood {
  answers('answer'),
  breaks('server error'),
  isEmpty('no data');

  const _Mood(this.label);

  final String label;
}

class _Server implements HttpClientAdapter {
  _Server(this.mood);

  final _Mood mood;
  final sent = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sent.add(_stable(_request(options)));
    final asJson = {
      Headers.contentTypeHeader: ['application/json'],
    };
    if (mood == _Mood.breaks) {
      return ResponseBody.fromString('{"error":"boom"}', 500, headers: asJson);
    }
    if (mood == _Mood.isEmpty) {
      return ResponseBody.fromString('{}', 200, headers: asJson);
    }
    if (options.responseType == ResponseType.bytes) {
      return ResponseBody.fromBytes(_bytes, 200);
    }
    if (options.responseType == ResponseType.stream) {
      return ResponseBody.fromString(
          'event: token\ndata: {"text":"Hello "}\n\n'
          'event: token\ndata: {"text":"you"}\n\n'
          'event: package\ndata: {"package_id":"p"}\n\n'
          'event: itinerary\ndata: {"city":"Ghadames"}\n\n'
          'event: done\ndata: {}\n\n',
          200);
    }
    final answer = _answers[options.path] ?? _answer;
    return ResponseBody.fromString(jsonEncode(answer), 200, headers: asJson);
  }

  static String _request(RequestOptions options) {
    final data = options.data;
    final body = switch (data) {
      null => '',
      final FormData form => ' form ${{
          for (final field in form.fields) field.key: field.value,
          for (final file in form.files)
            file.key: '${file.value.filename} ${file.value.contentType} '
                '${file.value.length}',
        }}',
      _ => ' ${jsonEncode(data)}',
    };
    final query = options.queryParameters;
    final wait = options.receiveTimeout?.inSeconds;
    return [
      '${options.method} ${options.path}',
      if (query.isNotEmpty) ' $query',
      body,
      if (options.headers.containsKey('X-Session-Refresh')) ' renewable',
      if (options.headers['Authorization'] != 'Bearer token') ' signed out',
      if (options.headers['Accept'] != 'application/json')
        ' accepts ${options.headers['Accept']}',
      if (wait != 30) ' waits $wait s',
    ].join();
  }

  @override
  void close({bool force = false}) {}
}

final _bytes = Uint8List.fromList([1, 2, 3]);
final _photo = XFile.fromData(_bytes,
    name: 'me.png', path: 'me.png', mimeType: 'image/png');
final _later = DateTime.utc(2027, 3, 14, 9);

const _user = {
  'id': 1,
  'name': 'Aya',
  'email': 'a@example.com',
  'phone': '091',
  'role': 'customer',
};
const _flightJson = {
  'id': 'fl1',
  'airline': 'Afriqiyah',
  'flight_number': '8U100',
  'origin_code': 'MJI',
  'origin_city': 'Tripoli',
  'destination_code': 'TUN',
  'destination_city': 'Tunis',
  'departure_time': '2027-03-04T09:00:00Z',
  'arrival_time': '2027-03-04T10:00:00Z',
  'economy_price': 120,
  'partner_listing_id': 77,
};
const _tripJson = {
  'id': 21,
  'origin_code': 'MJI',
  'origin_city': 'Tripoli',
  'destination_code': 'TUN',
  'destination_city': 'Tunis',
  'departure_date': '2027-03-04T09:00:00Z',
  'flight_number': '8U100',
  'price': 120,
};
const _bookingJson = {
  'id': 'b/1',
  'type': 'hotel',
  'title': 'Grand',
  'subtitle': 'Tripoli',
  'date': '2027-01-02T00:00:00Z',
  'end_date': '2027-01-05T00:00:00Z',
  'price': 300,
  'ref_code': 'ZT-H-1',
  'seats': ['1A'],
  'extras': <String>[],
  'reference': 'R1',
  'total_price': 140,
};
const _rideJson = {
  'id': 't1',
  'vehicle_type': 'sedan',
  'vehicle_name': 'Car',
  'max_passengers': 4,
  'price': 20,
  'pickup_location': 'Tripoli',
  'dropoff_location': 'Misrata',
  'pickup_time': '2027-01-02T12:00:00Z',
  'duration_minutes': 45,
  'provider_name': 'Rides',
  'partner_listing_id': 5,
  'pickup_lat': 32.1,
  'pickup_lng': 13.1,
  'dropoff_lat': 32.3,
  'dropoff_lng': 15.0,
};
const _monumentJson = {
  'id': '3',
  'name': 'Leptis Magna',
  'city': 'Khoms',
  'country': 'Libya',
  'category': 'historical',
  'latitude': 32.6,
  'longitude': 14.3,
};
const _offerJson = {
  'id': '7',
  'title': 'Desert',
  'location': 'Ghadames',
  'country': 'Libya',
  'price_per_person': 300,
  'duration_nights': 3,
};
const _announcementJson = {
  'id': '9',
  'title': 'Eid',
  'target': 'link',
  'link_url': 'https://example.com',
};
const _visaJson = {
  'id': 2,
  'full_name': 'Aya',
  'nationality': 'Tunisian',
  'status': 'pending',
  'date_of_birth': '1990-01-02',
  'passport_expiry': '2030-01-01',
  'arrival_date': '2027-02-03',
  'stay_days': 10,
  'created_at': '2027-01-01T00:00:00Z',
};

/// The answer to most requests: each reads its own part.
const _answer = <String, Object?>{
  ..._monumentJson,
  'rate': 5.25,
  'saved': true,
  'available': true,
  'paid': true,
  'attempted': true,
  'attempt_id': 31,
  'live': true,
  'session_id': 's1',
  'checkout_url': 'https://pay.example.com',
  'token': 'token',
  'user': _user,
  'methods': [
    {'id': 'moamalat', 'group': 'cards'},
    {'id': 'not known'},
  ],
  'offers': [_offerJson],
  'packages': [_offerJson],
  'flights': [_flightJson],
  'warnings': ['one provider is silent', ' '],
  'monuments': [_monumentJson],
  'attractions': [_monumentJson],
  'total_count': 1,
  'suggestions': [
    {
      'label': 'Leptis Magna',
      'city': 'Khoms',
      'country': 'Libya',
      'type': 'landmark',
      'id': 's1',
      'name': 'Tripoli',
      'display_name': 'Tripoli, Libya',
      'country_code': 'LY',
      'latitude': 32.6,
      'longitude': 14.3,
    },
  ],
  'reservations': [
    {'id': 1, 'title': 'Grand', 'customer_name': 'Aya', 'status': 'upcoming'},
  ],
  'customers': [_user],
  'partners': [
    {'id': 4, 'name': 'Sahara', 'service_type': 'car', 'status': 'active'},
  ],
  'announcements': [_announcementJson],
  'image_url': '/api/images/1',
  'listings': [
    {'id': 12, 'type': 'car', 'title': 'Kia', 'city': 'Tripoli', 'price': 30},
  ],
  'listing': {
    'id': 12,
    'type': 'car',
    'title': 'Kia',
    'city': 'Tripoli',
    'price': 30,
  },
  'driver': {'driver_name': 'Ali'},
  'airports': [
    {
      'code': 'MJI',
      'name': 'Mitiga',
      'city': 'Tripoli',
      'country': 'Libya',
      'iso_country': 'LY',
      'latitude': 32.9,
      'longitude': 13.3,
    },
  ],
  'results': [
    {'place_id': 'g1', 'name': 'Cafe', 'latitude': 32.1, 'longitude': 20.2},
  ],
  'favorites': [
    {
      'id': 'f1',
      'type': 'hotel',
      'title': 'Grand',
      'added_at': '2026-01-01T00:00:00.000Z',
    },
  ],
  'price_alerts': <Object>[],
  'price_alert': {
    'id': '55',
    'origin_code': 'MJI',
    'destination_code': 'TUN',
    'departure_date': '2027-03-04',
    'reference_price_usd': 120,
    'created_at': '2027-01-01T00:00:00Z',
  },
  'notifications': [
    {'id': 1, 'title': 'Booked', 'body': 'Grand', 'kind': 'booking'},
    {'id': 2, 'title': 'Reminder', 'body': 'Trip', 'kind': 'reminder'},
  ],
  'settings': {'currency': 'USD'},
  'preferences': {
    'budget_level': 'balanced',
    'interests': ['food'],
  },
  'requests': [
    {
      'id': 6,
      'full_name': 'Aya',
      'offer_title': 'Desert',
      'status': 'pending',
      'travelers': 2,
      'start_date': '2027-05-06',
      'created_at': '2027-01-01T00:00:00Z',
    },
  ],
  'applications': [_visaJson],
  'application': _visaJson,
  'trips': [_tripJson],
  'trip': _tripJson,
  'bookings': [_bookingJson],
  'booking': _bookingJson,
  'transfers': [_rideJson],
  'transfer': _rideJson,
  'items': [
    {
      ..._rideJson,
      'title': 'Kia Rio',
      'city': 'Tripoli',
      'available_vehicles': 2,
    },
    {
      'id': 'sold-out',
      'title': 'Kia',
      'city': 'Tripoli',
      'available_vehicles': 0
    },
  ],
  'hotels': [
    {'id': 'h1', 'name': 'Grand', 'latitude': 32.88, 'longitude': 13.19},
    {'id': 'h1', 'name': 'The same hotel again'},
    {'id': 'h2', 'name': 'Far', 'latitude': 20.0, 'longitude': 13.19},
  ],
  'status': 'ok',
  'reviews': [
    {'id': '1', 'item_id': 'h1', 'user_name': 'Aya', 'rating': 4},
  ],
  'review': {'id': '1', 'item_id': 'h1', 'user_name': 'Aya', 'rating': 4},
  'occupied_seats': ['2B'],
  'source': 'osrm',
  'points': [
    [32.1, 13.2],
    [32.2, 13.3],
  ],
};

/// Answers whose parts have another shape.
const _answers = <String, Map<String, Object?>>{
  '/admin/dashboard': {
    'summary': {'customer_count': 3, 'booked_value': 12.5},
  },
  '/admin/requests/pending': {'visas': 2, 'trips': 1},
  '/exchange-rates': {
    'base': 'USD',
    'fetched_at': '2027-01-01T00:00:00Z',
    'rates': [
      {'quote': 'EUR', 'rate': 0.9, 'date': '2027-01-01'},
    ],
  },
  '/flights/fl1/seats': {
    'row_count': 2,
    'seat_letters': ['A', 'B', 'C', 'D'],
    'occupied_seats': ['2B'],
    'extra_legroom_rows': [1],
    'fares': [
      {
        'id': 'economy',
        'label': 'Economy',
        'price': 120,
        'available_seats': 7,
        'shared_inventory': true,
      },
      {
        'id': 'business',
        'label': 'Business',
        'price': 300,
        'available_seats': 7,
        'shared_inventory': true,
      },
    ],
    'cabins': [
      {
        'id': '1',
        'name': 'Front',
        'rows': [1, 2],
        'total_seats': 8,
        'available_seats': 7,
      },
    ],
    'pricing': {
      'extras': {'extra_baggage': 18, 'flexible_ticket': 12},
      'extra_legroom_fee': 15,
      'tax_rate': 0.12,
      'booking_fee': 12,
    },
  },
};

final _offer = TravelPackage.fromJson(_offerJson);
final _monument = AttractionModel.fromJson(_monumentJson);
final _flight = FlightModel.fromJson(_flightJson);
final _trip = TripModel.fromJson(_tripJson);
final _booking = BookingModel.fromJson(_bookingJson);
final _ride = TransferModel.fromJson(_rideJson);
final _proposal = TravelPackageProposal.tryParse(const {
  'package_id': 'p1',
  'currency': 'USD',
  'total': 120,
  'items': [
    {'type': 'flight', 'ref': '77', 'summary': 'MJI → TUN', 'price': 120},
  ],
})!;

Announcement _announcement(String id) =>
    Announcement.fromJson({..._announcementJson, 'id': id});

PartnerListing _listing(int? id) => PartnerListing.fromJson({
      if (id != null) 'id': id,
      'type': 'car',
      'title': 'Kia',
      'city': 'Tripoli',
      'price': 30,
    });

FlightSearchParams _search(
        {DateTime? returnDate, List<DateTime> months = const []}) =>
    FlightSearchParams(
      originCode: 'MJI',
      originCity: 'Tripoli',
      destinationCode: 'TUN',
      destinationCity: 'Tunis',
      departureDate: DateTime(2027, 3, 4),
      returnDate: returnDate,
      isRoundTrip: returnDate != null,
      passengers: 2,
      flexibleDepartureMonths: months,
    );

Future<String> _flights(FlightSearchParams params) async {
  final answer = await const FlightsRepository().search(params);
  return '${_describe(answer.flights)} partial=${answer.isPartial}';
}

Future<String> _hotels(HotelSearchParams params,
    {double? priceMin, double? priceMax}) async {
  final answer = await const HotelsRepository()
      .search(params, currency: 'lyd', priceMin: priceMin, priceMax: priceMax);
  return '${answer.hotels.map((hotel) => hotel.id)} ${answer.warnings} '
      'failed=${answer.failed}';
}

Future<Object?> _package(Future<ApiResult<PackageOutcome>> asked) async {
  final result = await asked;
  final outcome = result.data;
  return outcome == null ? result : 'success ok=${outcome.ok}';
}
