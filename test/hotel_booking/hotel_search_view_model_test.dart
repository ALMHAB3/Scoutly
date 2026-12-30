import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_results_view_model.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_search_view_model.dart';

import 'fakes.dart';

void main() {
  late FakeHotelsRepository hotels;
  final now = DateTime(2027, 5, 1, 15, 30);

  HotelSearchViewModel open({String? city}) {
    final viewModel = HotelSearchViewModel(
      city: city,
      hotels: hotels,
      results: HotelResultsViewModel(hotels: hotels, comparison: comparison()),
      now: () => now,
    );
    addTearDown(viewModel.dispose);
    return viewModel;
  }

  setUp(() => hotels = FakeHotelsRepository());

  test('starts in a week for three nights and two guests', () {
    final viewModel = open(city: ' Sabha ');
    expect(viewModel.text, 'Sabha');
    expect(viewModel.checkIn, DateTime(2027, 5, 8));
    expect(viewModel.checkOut, DateTime(2027, 5, 11));
    expect(viewModel.nights, 3);
    expect((viewModel.rooms, viewModel.guests), (1, 2));
  });

  test('keeps the dates that can be booked', () {
    final viewModel = open()
      ..setDates(DateTime(2027, 4, 20, 9), DateTime(2027, 4, 25));
    expect(viewModel.checkIn, DateTime(2027, 5, 1));
    expect(viewModel.checkOut, DateTime(2027, 5, 2));

    final last = DateTime(2027, 5, 1 + 330);
    viewModel.setDates(DateTime(2028, 6, 1), DateTime(2028, 6, 9));
    expect(viewModel.checkIn, DateTime(2027, 5, 330));
    expect(viewModel.checkOut, last);
    expect(viewModel.bookable, (first: DateTime(2027, 5, 1), last: last));
  });

  test('a stay lasts a night at least', () {
    final viewModel = open()
      ..setDates(DateTime(2027, 6, 1, 10), DateTime(2027, 6, 1, 12));
    expect(viewModel.checkIn, DateTime(2027, 6, 1));
    expect(viewModel.checkOut, DateTime(2027, 6, 2));
  });

  test('every room has a guest', () {
    final viewModel = open()..setRooms(3);
    expect((viewModel.rooms, viewModel.guests), (3, 3));
    viewModel
      ..setGuests(5)
      ..setRooms(2);
    expect((viewModel.rooms, viewModel.guests), (2, 5));
  });

  test('a place must be chosen from the list', () async {
    final viewModel = open()..type('tri', language: 'en');
    expect(await viewModel.search(language: 'en'), isFalse);
    expect(viewModel.needsDestination, isTrue);
    expect(hotels.calls, ['destinations tri en']);

    viewModel.type('trip', language: 'en');
    expect(viewModel.needsDestination, isFalse);
    viewModel.choose(destination('Tripoli', localizedName: 'طرابلس'),
        language: 'ar');
    expect(viewModel.text, 'طرابلس');
    expect(viewModel.destinations.isLoading, isFalse);
    // Typing again gives the choice up.
    viewModel.type('طرابلسx', language: 'ar');
    expect(viewModel.destination, isNull);
  });

  test('searches the chosen place and remembers it', () async {
    final viewModel = open()
      ..choose(destination('Tripoli', localizedName: 'طرابلس'), language: 'ar')
      ..setRooms(2);
    final covered = <String>[];
    final found = await viewModel.search(
      language: 'ar',
      waiting: (city) => <T>(work) {
        covered.add(city);
        return work();
      },
    );

    expect(found, isTrue);
    expect(covered, ['طرابلس']);
    expect(hotels.calls, ['search Tripoli USD', 'remember طرابلس']);
    final params = viewModel.results.params!;
    expect((params.latitude, params.longitude), (32.9, 13.2));
    expect((params.rooms, params.guests, params.nights), (2, 2, 3));
  });

  test('searches around the customer', () async {
    final viewModel = open();
    final covered = <String>[];
    final searching = viewModel.searchNearby(
      language: 'en',
      unknownPlace: 'Nearby',
      waiting: (city) => <T>(work) {
        covered.add(city);
        return work();
      },
    );
    expect(viewModel.isLocating, isTrue);
    expect(await searching, isTrue);

    expect(viewModel.isLocating, isFalse);
    expect(viewModel.text, 'Misrata');
    expect(covered, ['Misrata']);
    expect(hotels.calls, ['place', 'near 32.325 15.061']);
    expect(viewModel.results.params?.city, 'Misrata');
  });

  test('says why the customer cannot be found', () async {
    hotels.locationError = CurrentLocationError.serviceDisabled;
    final viewModel = open();
    expect(await viewModel.searchNearby(language: 'en', unknownPlace: 'Nearby'),
        isFalse);
    expect(viewModel.locationError, CurrentLocationError.serviceDisabled);
    expect(viewModel.isLocating, isFalse);
    expect(hotels.calls, ['place']);

    viewModel.type('t', language: 'en');
    expect(viewModel.locationError, isNull);
  });
}
