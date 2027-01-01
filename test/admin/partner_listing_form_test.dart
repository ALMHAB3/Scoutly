import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/admin/view_models/listing_attributes.dart';

import 'package:scoutly/features/admin/view_models/partner_listing_form_view_model.dart';
import 'package:scoutly/features/aircraft/aircraft_catalog.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/libyan_cities.dart';
import 'package:scoutly/models/partner_dashboard_model.dart';

import 'fakes.dart';

ListingPhoto photo(String name) => (filename: name, bytes: Uint8List(1));

PartnerListingFormViewModel form(
  String type, {
  PartnerListing? existing,
  FakePartner? partner,
  Future<LatLng> Function()? locate,
  List<ListingPhoto> photos = const [],
}) =>
    PartnerListingFormViewModel(
      type: type,
      existing: existing,
      partner: partner ?? FakePartner(),
      locate: locate ?? () async => const LatLng(32.9, 13.2),
      pickPhoto: () async => photos.firstOrNull,
      pickPhotos: () async => photos,
      searchDelay: Duration.zero,
    );

/// A form where only the photo of the car is missing.
PartnerListingFormViewModel car(
        {FakePartner? partner, List<ListingPhoto>? photos}) =>
    form('car', partner: partner, photos: photos ?? [photo('car.jpg')])
      ..write(ListingField.title, 'Corolla')
      ..write(ListingField.city, 'Tripoli')
      ..write(ListingField.location, '32.9, 13.2')
      ..write(ListingField.price, '40')
      ..writeAttribute('brand', 'Toyota')
      ..writeAttribute('model', 'Corolla')
      ..writeAttribute('pickup_address', 'Airport road');

PartnerListingFormViewModel flight({PartnerListing? existing}) =>
    form('flight', existing: existing)
      ..write(ListingField.title, 'Morning flight')
      ..write(ListingField.origin, 'Tripoli [MJI]')
      ..write(ListingField.destination, 'Benghazi')
      ..write(ListingField.departure, '2030-01-01 08:00')
      ..write(ListingField.arrival, '2030-01-01 09:30')
      ..write(ListingField.price, '90');

PartnerListingFormViewModel hotel({
  FakePartner? partner,
  List<ListingPhoto> photos = const [],
  Map<String, dynamic> attributes = const {},
}) =>
    form('hotel',
        partner: partner,
        photos: photos,
        existing: listing('hotel', attributes: {
          'location_name': 'Old town',
          'google_maps_url': '32.9, 13.2',
          'latitude': 32.9,
          'longitude': 13.2,
          'place_id': 'old-place',
          'google_place_id': 'old-place',
          'google_rating': 4.5,
          ...attributes,
        }));

void main() {
  group('attributes of a listing', () {
    test('start with usual values and are read by kind', () {
      expect(listingAttributes('hotel'),
          ['tax_and_fees_percentage', 'available_rooms']);
      expect(listingAttributes('flight'),
          ['duration_minutes', 'seat_class', 'business_price', 'first_price']);
      expect(listingAttributes('car'), isNot(contains('features')));
      expect(attributeKind('car', 'category'), AttributeKind.choice);
      expect(attributeKind('package', 'category'), AttributeKind.text);
      expect(attributeKind('car', 'has_gps'), AttributeKind.yesNo);
      expect(attributeKind('package', 'highlights'), AttributeKind.list);

      expect(parseAttribute('highlights', 'a, ,b '), ['a', 'b']);
      expect(parseAttribute('seats', '4.0'), 4);
      expect(parseAttribute('insurance_fee', '4.5'), 4.5);
      expect(parseAttribute('first_price', ' '), isNull);
      expect(parseAttribute('brand', ' Kia '), 'Kia');
    });

    test('are checked', () {
      const missing = ListingFieldProblem.missing;
      const invalid = ListingFieldProblem.invalid;
      for (final (key, text, problem) in [
        ('brand', ' ', missing),
        ('engine', '', null),
        ('year', '', missing),
        ('year', '0', invalid),
        ('seats', '0', invalid),
        ('seats', '2.5', invalid),
        ('seats', 'many', invalid),
        ('seats', '4', null),
        ('insurance_fee', '', invalid),
        ('insurance_fee', '-1', invalid),
        ('insurance_fee', '1.5', null),
        ('insurance_fee', 'NaN', invalid),
        ('first_price', '', null),
        ('rating', '5.1', invalid),
        ('doors', '1', invalid),
        ('doors', '10', invalid),
        ('doors', '', null),
        ('tax_and_fees_percentage', '101', invalid),
        ('available_rooms', '0', null),
      ]) {
        expect(attributeProblem(key, text), problem, reason: '$key "$text"');
      }
    });

    test('on a card: at most six, nothing private, nothing shown twice', () {
      final details = listingDetails(
        listing('hotel', attributes: {
          'partner_id': 3,
          'contact_phone': '0911',
          'amenities': ['Pool'],
          'room_view': 'sea',
          'checkIn': '14:00',
          'pets': true,
          'empty': ' ',
          'a1': 1, 'a2': 2, 'a3': 3, 'a4': 4, //
        }),
        yes: 'Yes',
        no: 'No',
      );
      expect(details, [
        ('Room View', 'sea'),
        ('Check In', '14:00'),
        ('Pets', 'Yes'),
        ('A1', '1'),
        ('A2', '2'),
        ('A3', '3'),
      ]);
    });

    test('as text: long ones are cut and lists shortened', () {
      String? text(Object? value) => attributeText(value, yes: 'Y', no: 'N');
      expect(text(false), 'N');
      expect(text('null'), isNull);
      expect(text({'a': 1}), isNull);
      expect(text(double.nan), isNull);
      expect(text(['a', '', 'b', 'c', 'd']), 'a, b, c');
      expect(text('x' * 90), '${'x' * 77}…');
    });
  });

  group('the listing form', () {
    test('is not finished while a field is wrong', () async {
      final page = form('hotel');
      expect(page.isNew, isTrue);
      expect(await page.build(), isNull);
      expect(page.problem, isNull, reason: 'the fields say it themselves');
      expect(page.isSaving, isFalse);
      for (final field in [
        ListingField.title,
        ListingField.city,
        ListingField.country,
        ListingField.location,
        ListingField.locationName,
      ]) {
        expect(page.fieldProblem(field), ListingFieldProblem.missing);
      }
      page.write(ListingField.location, 'somewhere');
      expect(page.fieldProblem(ListingField.location),
          ListingFieldProblem.invalid);
      page.write(ListingField.location, 'https://maps.google.com/?q=100%');
      expect(page.fieldProblem(ListingField.location),
          ListingFieldProblem.invalid);
    });

    test('takes the country from the city', () {
      final page = form('car');
      expect(page.fieldProblem(ListingField.country), isNull);
      page.write(ListingField.city, 'tripoli');
      expect(page.text(ListingField.country), 'Libya');
    });

    test('needs a price of zero or more', () async {
      for (final price in ['', 'x', '-1', 'NaN']) {
        final page = car()..write(ListingField.price, price);
        expect(await page.build(), isNull);
        expect(page.problem, ListingProblem.price);
      }
    });

    test('keeps every tag once', () {
      final page = form('hotel')..addTags(' Pool, wifi,pool ,,WiFi');
      expect(page.tags, ['Pool', 'wifi']);
      page.removeTag('Pool');
      expect(page.tags, ['wifi']);
    });

    test('searches airports, and only the last question counts', () async {
      final fake = FakePartner()
        ..onSearch = (query) async => [
              AirportOption.fromJson({'code': 'TUN', 'city': 'Tunis'})
            ];
      final page = form('flight', partner: fake);
      expect(await page.airports('t'), isNotEmpty);
      expect(fake.calls, isEmpty, reason: 'one letter is searched here');
      final first = page.airports('tu');
      final second = page.airports('tun');
      expect(await first, isEmpty);
      expect((await second).single.city, 'Tunis');
      expect(fake.calls, [('airports', 'tun')]);

      fake.onSearch = (_) => throw StateError('offline');
      expect((await page.airports('trip')).map((a) => a.city),
          contains('Tripoli'));
    });
  });

  group('a flight', () {
    test('is built from its airports, times and aircraft', () async {
      final result = (await flight().build())!;
      expect(result.city, 'Tripoli');
      expect(result.imageUrl, '');
      expect(result.attributes, containsPair('origin_code', 'MJI'));
      expect(result.attributes, containsPair('destination_code', 'BEN'));
      expect(result.attributes,
          containsPair('departure_time', '2030-01-01T08:00:00.000'));
      expect(result.attributes['seats_available'],
          result.attributes['seat_capacity']);
    });

    test('can use the second airport of a city', () async {
      final second = AirportOption.fromJson(
          {'code': 'TIP', 'city': 'Tripoli', 'country': 'Libya'});
      final page = flight()..choose(ListingField.origin, second);
      expect(page.text(ListingField.origin), 'Tripoli [TIP]');
      final result = (await page.build())!;
      expect(result.attributes, containsPair('origin_code', 'TIP'));
      expect(result.attributes, containsPair('location_code', 'TIP'));
    });

    test('arrives after it departs', () async {
      final page = flight()..write(ListingField.arrival, '2030-01-01 08:00');
      expect(await page.build(), isNull);
      expect(page.problem, ListingProblem.flightTimes);
    });

    test('keeps its aircraft once seats are booked', () async {
      final sold = listing('flight', attributes: {
        'aircraft_model': libyanFleetAircraft.first.id,
        'seats_available': 3,
      });
      final page = flight(existing: sold)
        ..aircraftId = libyanFleetAircraft.last.id;
      expect(await page.build(), isNull);
      expect(page.problem, ListingProblem.aircraftHasBookings);
      page.aircraftId = libyanFleetAircraft.first.id;
      expect((await page.build())!.attributes['seats_available'], 3);
    });
  });

  group('a hotel', () {
    test('needs a photo', () async {
      final page = form('hotel')
        ..write(ListingField.title, 'Hotel')
        ..write(ListingField.city, 'Tripoli')
        ..write(ListingField.location, '32.9, 13.2')
        ..write(ListingField.locationName, 'Old town')
        ..write(ListingField.price, '80');
      expect(await page.build(), isNull);
      expect(page.problem, ListingProblem.hotelPhoto);
    });

    test('uploads its photos; the old main photo joins the gallery', () async {
      final fake = FakePartner();
      final page = hotel(partner: fake, photos: [
        photo('new.jpg')
      ], attributes: {
        'gallery_images': ['https://server/1.jpg', 'https://server/2.jpg'],
      });
      await page.chooseMainPhoto();
      await page.addPhotos();
      page.removePhoto(0);
      final building = page.build();
      expect(page.isSaving, isTrue);
      final result = (await building)!;
      expect(result.imageUrl, 'https://server/new.jpg');
      expect(result.attributes['gallery_images'], [
        'https://server/main.jpg',
        'https://server/2.jpg',
        'https://server/new.jpg',
      ]);
      expect(fake.calls, hasLength(2));
    });

    test('a refused photo is told, and it can be tried again', () async {
      final fake = FakePartner()
        ..uploads = {'big.jpg': ApiResult.failure('too big')};
      final page = hotel(partner: fake, photos: [photo('big.jpg')]);
      await page.addPhotos();
      expect(await page.build(), isNull);
      expect(page.problem, ListingProblem.refused);
      expect(page.serverError, 'too big');
      expect(page.isSaving, isFalse);
      page.removeNewPhoto(0);
      expect(await page.build(), isNotNull);
      expect(page.problem, isNull);
    });

    test('forgets the old place when it moves, never the rating', () async {
      final same = (await hotel().build())!.attributes;
      expect(same, containsPair('place_id', 'old-place'));
      expect(same.containsKey('google_rating'), isFalse,
          reason: 'the server reads it itself');

      final page = hotel()
        ..write(ListingField.location, 'https://maps.app.goo.gl/abc');
      final moved = (await page.build())!.attributes;
      expect(moved.keys, isNot(contains('place_id')));
      expect(moved.keys, isNot(contains('latitude')));
      expect(moved,
          containsPair('google_maps_url', 'https://maps.app.goo.gl/abc'));
    });
  });

  group('a car', () {
    test('needs a photo, which is uploaded', () async {
      final fake = FakePartner();
      final page = car(partner: fake);
      expect(await page.build(), isNull);
      expect(page.problem, ListingProblem.carPhoto);
      await page.chooseMainPhoto();
      final result = (await page.build())!;
      expect(result.imageUrl, 'https://server/car.jpg');
      expect(result.attributes, containsPair('latitude', 32.9));
      expect(result.attributes, containsPair('brand', 'Toyota'));
      expect(result.attributes.keys, isNot(contains('engine')));
      expect(fake.calls, [('upload', 'car', 'car.jpg')]);
    });

    test('waits inside its own city', () async {
      final page = car()..write(ListingField.city, 'Benghazi');
      await page.chooseMainPhoto();
      expect(await page.build(), isNull);
      expect(page.problem, ListingProblem.pickupOutsideCity);
      page.chooseCity(libyanCities.first);
      expect(page.problem, isNull);
      expect(await page.build(), isNotNull);
    });

    test('can wait in any Libyan city, in either language', () async {
      for (final written in ['Zawiya', 'الزاوية']) {
        final page = car()
          ..write(ListingField.city, written)
          ..write(ListingField.location, '32.7571, 12.7276');
        await page.chooseMainPhoto();
        final result = (await page.build())!;
        expect(result.city, 'Zawiya');
        expect(result.country, 'Libya');
        expect(result.attributes, containsPair('location_code', ''));
      }
      final page = car()..write(ListingField.city, 'Zaw');
      expect(page.fieldProblem(ListingField.city), ListingFieldProblem.missing);
    });

    test('is offered the cities from the first letter', () {
      List<String> cities(String typed) =>
          [for (final city in form('car').cities(typed)) city.name];
      expect(cities(''), hasLength(libyanCities.length));
      expect(cities('ز'), containsAll(['Zawiya', 'Zliten', 'Zuwara']));
      expect(cities('zaw').first, 'Zawiya');
    });

    test('opens the map on its city', () {
      final page = form('car');
      expect(page.mapStart, const LatLng(32.8872, 13.1913));
      page.write(ListingField.city, 'الكفرة');
      expect(page.mapStart, const LatLng(24.1789, 23.3103));
    });

    test('may wait at the airport of its city or outside the town', () async {
      for (final (city, place) in [
        // Closer to Shahhat, and to Zawiya: both were allowed before.
        ('Al Bayda', '32.7887, 21.9643'),
        ('Tripoli', '32.80, 12.90'),
      ]) {
        final page = car()
          ..write(ListingField.city, city)
          ..write(ListingField.location, place);
        await page.chooseMainPhoto();
        expect(await page.build(), isNotNull, reason: city);
      }
    });

    test('is the only listing for a city without an airport', () {
      for (final type in ['hotel', 'package']) {
        final page = form(type)..write(ListingField.city, 'Zawiya');
        expect(
            page.fieldProblem(ListingField.city), ListingFieldProblem.missing);
      }
    });

    test('is put where the partner stands, or on the map', () async {
      final page = form('car');
      expect(page.pin, isNull);
      await page.locate();
      expect(page.text(ListingField.location), '32.900000, 13.200000');
      page.pin = const LatLng(32, 13);
      expect(page.pin, const LatLng(32, 13));

      final lost = form('car',
          locate: () async => throw const CurrentLocationException(
              CurrentLocationError.permissionDenied));
      await lost.locate();
      expect(lost.pin, isNull);
      expect(lost.problem, ListingProblem.location);
    });

    test('old free text becomes one of the choices', () {
      final page = form('car',
          existing: listing('car',
              attributes: {'category': ' SUV ', 'transmission': 'tiptronic'}));
      expect(page.attribute('category'), 'suv');
      expect(page.attribute('transmission'), 'automatic');
    });
  });

  test('a ride needs two cities and a time', () async {
    final page = form('transfer')
      ..write(ListingField.title, 'Airport ride')
      ..write(ListingField.price, '20')
      ..write(ListingField.pickupCity, 'Tripoli')
      ..write(ListingField.dropoffCity, 'Misrata');
    expect(page.fieldProblem(ListingField.pickupTime),
        ListingFieldProblem.missing);
    expect(await page.build(), isNull);
    page.setTime(ListingField.pickupTime, DateTime(2030, 1, 2, 3, 4));
    expect(page.text(ListingField.pickupTime), '2030-01-02 03:04');
    final result = (await page.build())!;
    expect(result.city, 'Tripoli');
    expect(result.attributes, containsPair('dropoff_location', 'Misrata'));
    expect(result.attributes,
        containsPair('pickup_time', '2030-01-02T03:04:00.000'));
  });
}
