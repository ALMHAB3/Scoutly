import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_destinations_view_model.dart';
import 'package:scoutly/models/hotel_destination_suggestion.dart';

import 'fakes.dart';

void main() {
  late FakeHotelsRepository hotels;
  late HotelDestinationsViewModel viewModel;

  setUp(() {
    hotels = FakeHotelsRepository();
    viewModel = HotelDestinationsViewModel(hotels: hotels);
  });

  testWidgets('asks once the customer stops typing', (tester) async {
    viewModel.type('l', language: 'en');
    expect(viewModel.isLoading, isFalse);
    viewModel.type('lo', language: 'en');
    viewModel.type(' lon ', language: 'ar-LY');
    expect(viewModel.isLoading, isTrue);
    expect(hotels.calls, isEmpty);

    await tester.pump(const Duration(milliseconds: 350));
    expect(hotels.calls, ['destinations lon ar']);
    expect(viewModel.isLoading, isFalse);
    expect(viewModel.suggestions.single.name, 'Tripoli');
    viewModel.dispose();
  });

  testWidgets('the cities of Libya are there while the customer types',
      (tester) async {
    List<String> names() =>
        [for (final place in viewModel.suggestions) place.name];
    viewModel.type('ط', language: 'ar');
    expect(names(), ['Tripoli', 'Tobruk']);
    expect(viewModel.isLoading, isFalse);

    hotels.onDestinations = (_) async =>
        [destination('Tripoli'), destination('Tripoli Medina')];
    viewModel.type('طر', language: 'ar');
    expect(names(), ['Tripoli']);
    expect(viewModel.suggestions.single.localizedName, 'طرابلس');
    expect(viewModel.suggestions.single.countryCode, 'LY');
    expect(hotels.calls, isEmpty);

    // The server may know more places.
    await tester.pump(const Duration(milliseconds: 350));
    expect(hotels.calls, ['destinations طر ar']);
    expect(names(), ['Tripoli', 'Tripoli Medina']);

    hotels.onDestinations = (_) async => throw StateError('offline');
    await viewModel.ask('بنغ', language: 'ar');
    expect(names(), ['Benghazi']);
    expect(viewModel.hasFailed, isFalse);
    viewModel.dispose();
  });

  testWidgets('a late answer does not replace a newer one', (tester) async {
    final slow = Completer<List<HotelDestinationSuggestion>>();
    hotels.onDestinations = (query) =>
        query == 'lo' ? slow.future : Future.value([destination('Paris')]);
    viewModel.type('lo', language: 'en');
    await tester.pump(const Duration(milliseconds: 350));
    viewModel.type('par', language: 'en');
    await tester.pump(const Duration(milliseconds: 350));
    slow.complete([destination('London')]);
    await tester.pump();

    expect(viewModel.suggestions.single.name, 'Paris');
    expect(hotels.calls,
        ['destinations lo en', 'unneeded lo', 'destinations par en']);
    viewModel.dispose();
  });

  testWidgets('says when the places cannot be read', (tester) async {
    hotels.onDestinations = (_) async => throw StateError('offline');
    await viewModel.ask('med', language: 'en');
    expect(viewModel.hasFailed, isTrue);
    expect(viewModel.isLoading, isFalse);

    viewModel.type('t', language: 'en');
    expect(viewModel.hasFailed, isFalse);
    viewModel.dispose();
  });

  testWidgets('asking at once does not wait, nor ask twice', (tester) async {
    viewModel.type('tri', language: 'en');
    await viewModel.ask('tri', language: 'en');
    await viewModel.ask('tri ', language: 'en');
    await tester.pump(const Duration(seconds: 1));
    expect(hotels.calls, ['destinations tri en']);
    viewModel.dispose();
  });

  testWidgets(
      'nothing is asked any more once a place is chosen or the page '
      'is closed', (tester) async {
    viewModel.type('tri', language: 'en');
    viewModel.clear();
    await tester.pump(const Duration(seconds: 1));
    expect(hotels.calls, isEmpty);
    expect(viewModel.isLoading, isFalse);

    viewModel.type('tri', language: 'en');
    viewModel.dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(hotels.calls, isEmpty);
  });
}
