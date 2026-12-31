import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/attractions/data/attraction_search.dart';
import 'package:scoutly/features/attractions/view_models/attractions_view_model.dart';
import 'package:scoutly/features/attractions/views/attraction_category.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/attraction_place_suggestion.dart';
import 'package:scoutly/models/attraction_search_page.dart';

import 'fakes.dart';

void main() {
  late FakeAttractionsRepository places;
  late AttractionsViewModel viewModel;

  setUp(() {
    places = FakeAttractionsRepository();
    viewModel = AttractionsViewModel(places: places);
  });
  tearDown(() => viewModel.dispose());

  List<String> shown() => [for (final place in viewModel.results) place.id];

  group('opening', () {
    test('repeats the last search', () async {
      places.last = const AttractionSearch(
          city: 'Rabat', country: 'ma', display: 'Rabat, Morocco');
      places.onSearch = (_) async => page([landmark('kasbah')]);

      expect(await viewModel.open(language: 'ar'), 'Rabat, Morocco');

      expect(places.requests.single.search.city, 'Rabat');
      expect(places.requests.single.search.country, 'ma');
      expect(shown(), ['kasbah']);
      expect(viewModel.isLoading, isFalse);
    });

    test('looks around the customer without a last search', () async {
      places.here = placeIn('Misrata');

      expect(await viewModel.open(language: 'ar'), 'Misrata');

      expect(places.requests.single.search.city, 'Misrata');
      expect(places.requests.single.search.country, 'Libya');
      // Where the customer stands is not something they searched for.
      expect(places.remembered, isNull);
    });

    for (final (name, here) in [
      ('without a location', null),
      ('in a place without a name', placeIn(null)),
    ]) {
      test('shows landmarks from all cities $name', () async {
        places.here = here;
        places.storedFeatured = [landmark('cyrene')];

        expect(await viewModel.open(language: 'ar'), isNull);

        expect(shown(), ['cyrene']);
        expect(places.requests, isEmpty);
        expect(viewModel.hasSearched, isFalse);
        expect(viewModel.isLoading, isFalse);
      });
    }

    test('shows nothing when those cannot be read either', () async {
      places.storedFeatured = null;

      expect(await viewModel.open(language: 'ar'), isNull);

      expect(shown(), isEmpty);
      expect(viewModel.hasError, isFalse);
      expect(viewModel.isLoading, isFalse);
    });

    test('gives way to what the customer types meanwhile', () async {
      places.last = const AttractionSearch(city: 'Rabat', display: 'Rabat');
      final answer = Completer<AttractionSearchPage>();
      places.onSearch = (_) => answer.future;

      final opened = viewModel.open(language: 'ar');
      await pumpEventQueue();
      viewModel.type('Tri', language: 'ar');
      answer.complete(page([landmark('kasbah')]));

      // Otherwise the screen would write "Rabat" over the typed text.
      expect(await opened, isNull);
      expect(shown(), isEmpty);
    });
  });

  group('suggestions', () {
    test('wait for the last key and ignore an older text', () async {
      places.onSuggest = (query) async => [suggestion(query)];

      final older = viewModel.suggestions('Tr', language: 'en');
      final latest = viewModel.suggestions('Tripoli', language: 'en');

      expect(await older, isEmpty);
      expect((await latest).single.label, 'Tripoli');
      expect(places.asked, ['Tripoli']);
    });

    test('are asked for once for the same text', () async {
      places.onSuggest = (query) async => [suggestion(query)];

      final first = viewModel.suggestions('Tripoli', language: 'en');
      final second = viewModel.suggestions(' Tripoli ', language: 'en');

      expect(await first, await second);
      expect(places.asked, ['Tripoli']);
    });

    test('are not asked for a single letter', () async {
      expect(await viewModel.suggestions('T', language: 'en'), isEmpty);
      expect(places.asked, isEmpty);
    });

    test('stay empty when the server refuses', () async {
      places.onSuggest = (_) async => throw Exception('no connection');

      expect(await viewModel.suggestions('Tripoli', language: 'en'), isEmpty);
    });
  });

  group('typing', () {
    testWidgets('searches once the customer pauses', (tester) async {
      places.onSuggest = (query) async => [suggestion(query, city: 'Sirt')];
      var searches = 0;

      viewModel.type('Si', language: 'ar', onSearch: () => searches++);
      await tester.pump(const Duration(milliseconds: 600));
      viewModel.type('Sirt', language: 'ar', onSearch: () => searches++);
      await tester.pump(const Duration(milliseconds: 600));
      expect(places.requests, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      expect(searches, 1);
      expect(places.asked, ['Sirt']);
      expect(places.requests.single.search.city, 'Sirt');
    });

    testWidgets('a single letter starts no search and an empty text clears',
        (tester) async {
      viewModel.type('S', language: 'ar');
      await tester.pump(const Duration(seconds: 2));
      expect(places.requests, isEmpty);

      viewModel.type('Sirt', language: 'ar');
      viewModel.type(' ', language: 'ar');
      await tester.pump(const Duration(seconds: 2));
      expect(places.requests, isEmpty);
      expect(places.calls, ['cancel']);
    });

    testWidgets('goes on when a category is chosen meanwhile', (tester) async {
      await viewModel.submit('Tripoli', language: 'ar');
      viewModel.type('Sirt', language: 'ar');
      viewModel.setCategory('museum');
      await tester.pump(const Duration(seconds: 1));

      expect(places.requests.last.search.display, 'Sirt');
      expect(places.requests.last.category, 'museum');
    });

    test('an older search does not end the newer one', () async {
      final answer = Completer<AttractionSearchPage>();
      places.onSearch = (_) => answer.future;
      final searching = viewModel.searchCity('Tripoli', language: 'en');
      await pumpEventQueue();
      expect(viewModel.isLoading, isTrue);

      viewModel.type('Sirt', language: 'en');
      expect(viewModel.isLoading, isFalse);
      answer.complete(page([landmark('arch')]));
      await searching;

      expect(shown(), isEmpty);
    });

    testWidgets('nothing is searched after the screen was closed',
        (tester) async {
      final closed = AttractionsViewModel(places: places);
      closed.type('Sirt', language: 'ar');
      closed.dispose();
      await tester.pump(const Duration(seconds: 2));
      expect(places.requests, isEmpty);
    });
  });

  group('searching', () {
    test('uses the suggestions that were asked for the same text', () async {
      places.onSuggest = (query) async => [suggestion(query, city: 'Sirt')];
      final asked = viewModel.suggestions('Old Sirt', language: 'ar');

      await viewModel.submit('Old Sirt', language: 'ar');
      await asked;

      expect(places.asked, ['Old Sirt']);
      expect(places.requests.single.search.city, 'Sirt');
      expect(places.requests.single.search.display, 'Old Sirt');
    });

    test('sends the typed text when no suggestion matches', () async {
      await viewModel.submit(' Awjila ', language: 'en');

      final search = places.requests.single.search;
      expect(search.city, 'Awjila');
      expect(search.query, 'Awjila');
      expect(places.remembered?.display, 'Awjila');
    });

    test('says that a place is not known', () async {
      places.onSearch =
          (_) async => throw const AttractionCityNotFoundException();

      await viewModel.submit('No Such Place', language: 'en');

      expect(viewModel.cityNotFound, isTrue);
      expect(viewModel.hasError, isFalse);
      expect(viewModel.isLoading, isFalse);
      expect(places.remembered, isNull);
    });

    test('can be repeated after an error', () async {
      places.onSearch = (_) async => throw Exception('no connection');
      await viewModel.submit('Sirt', language: 'en');
      expect(viewModel.hasError, isTrue);

      places.onSearch = (_) async => page([landmark('market')]);
      await viewModel.retry();

      expect(viewModel.hasError, isFalse);
      expect(shown(), ['market']);
      expect(places.requests.last.search, same(places.requests.first.search));
    });

    test('a chosen city goes by its own name and a country without a city',
        () async {
      await viewModel.choose(
          suggestion('Rome, United States of America',
              city: '', countryCode: 'us'),
          language: 'en');
      expect(
          places.requests.last.search.city, 'Rome, United States of America');
      expect(places.requests.last.search.country, 'us');

      await viewModel.choose(suggestion('Libya', type: 'country'),
          language: 'en');
      expect(places.requests.last.search.city, '');
      expect(places.requests.last.search.country, 'ly');
    });

    test('a chosen place sends its position and bounds', () async {
      await viewModel.choose(
          const AttractionPlaceSuggestion(
            label: 'Museum, Rome',
            city: 'Rome',
            country: 'Italy',
            countryCode: '',
            resultType: 'city',
            placeId: 'geo-place-1',
            latitude: 41.9,
            longitude: 12.5,
            south: 41.8,
            west: 12.4,
            north: 42.0,
            east: 12.6,
          ),
          language: 'en');

      final search = places.requests.single.search;
      expect(search.country, 'Italy');
      expect((search.latitude, search.longitude), (41.9, 12.5));
      expect((search.south, search.west, search.north, search.east),
          (41.8, 12.4, 42.0, 12.6));
      expect(search.placeId, 'geo-place-1');
    });

    test('a landmark is sent by name, a city is not', () async {
      await viewModel.choose(suggestion('لبدة الكبرى', type: 'landmark'),
          language: 'ar');
      await viewModel.choose(suggestion('الخمس'), language: 'ar');

      expect([for (final request in places.requests) request.search.query],
          ['لبدة الكبرى', null]);
    });

    test('clearing forgets everything', () async {
      places.onSearch = (_) async => page([landmark('arch')], hasMore: true);
      await viewModel.submit('Tripoli', language: 'en');

      viewModel.clear();

      expect(shown(), isEmpty);
      expect(viewModel.hasSearched, isFalse);
      expect(viewModel.hasMore, isFalse);
      expect(viewModel.isLoading, isFalse);
      expect(places.calls, ['cancel']);
    });
  });

  group('more results', () {
    test('are added once', () async {
      places.onSearch = (request) async => request.offset == 0
          ? page([for (var i = 0; i < 40; i++) landmark('$i')], hasMore: true)
          : page([landmark('39'), landmark('40')]);
      await viewModel.submit('Rome', language: 'en');

      await viewModel.loadMore();

      expect([for (final request in places.requests) request.offset], [0, 40]);
      expect(shown(), hasLength(41));
      expect(viewModel.hasMore, isFalse);
      await viewModel.loadMore();
      expect(places.requests, hasLength(2));
    });

    test('can be asked for again after an error', () async {
      places.onSearch = (request) async => request.offset == 0
          ? page([landmark('arch')], hasMore: true)
          : throw Exception('no connection');
      await viewModel.submit('Tripoli', language: 'en');

      await viewModel.loadMore();

      expect(shown(), ['arch']);
      expect(viewModel.isLoadingMore, isFalse);
      expect(viewModel.hasMore, isTrue);
    });

    test('of an older search are ignored', () async {
      final more = Completer<AttractionSearchPage>();
      places.onSearch = (request) => request.offset == 0
          ? Future.value(page([landmark('arch')], hasMore: true))
          : more.future;
      await viewModel.submit('Tripoli', language: 'en');
      final loading = viewModel.loadMore();
      viewModel.clear();

      more.complete(page([landmark('late')]));
      await loading;

      expect(shown(), isEmpty);
    });
  });

  group('categories', () {
    test('filter at once and search again', () async {
      places.onSearch = (_) async => page([
            landmark('arch'),
            landmark('shore', category: 'beach'),
          ]);
      await viewModel.submit('Tripoli', language: 'en');

      viewModel.setCategory('beach');

      expect(shown(), ['shore']);
      await pumpEventQueue();
      expect(shown(), ['shore']);
      expect(
          places.requests.map((request) => request.category), [null, 'beach']);
    });

    test('markets stay under the landmarks', () async {
      places.storedFeatured = [
        landmark('souq', category: 'market'),
        landmark('mosque', category: 'architecture'),
      ];
      await viewModel.open(language: 'en');

      viewModel.setCategory('landmark');

      expect(shown(), ['souq']);
      expect(places.requests, isEmpty);
    });

    test('that do not exist change nothing', () {
      viewModel.setCategory('cafe');
      expect(viewModel.selectedCategory, 'all');
    });

    test('parks have a filter, a picture and a name', () async {
      places.storedFeatured = [
        landmark('hilal', category: 'park'),
        landmark('flagpole', category: 'landmark'),
      ];
      await viewModel.open(language: 'en');
      viewModel.setCategory('park');
      expect(shown(), ['hilal']);

      expect(attractionCategoryIcon('park'), Icons.park_rounded);
      expect(
          attractionCategoryLabel(
              lookupAppLocalizations(const Locale('ar')), 'park'),
          'حدائق');
      expect(
          attractionCategoryLabel(
              lookupAppLocalizations(const Locale('en')), 'park'),
          'Parks');
    });
  });

  test('only landmarks count as landmarks', () {
    expect(landmark('x', category: 'Historical').isLandmark, isTrue);
    expect(landmark('x', category: 'market').isLandmark, isTrue);
    expect(landmark('x', category: 'cafe').isLandmark, isFalse);
    expect(landmark('x', category: 'shopping').isLandmark, isFalse);
  });

  group('a pull', () {
    Future<void> open(List<String> ids) async {
      places
        ..last = const AttractionSearch(city: 'Tripoli', display: 'Tripoli')
        ..onSearch = (_) async =>
            page([for (final id in ids) landmark(id)], hasMore: true);
      await viewModel.open(language: 'ar');
      places.requests.clear();
    }

    test('repeats the search from its start without a loader', () async {
      await open(['arch']);
      viewModel.setCategory('historical');
      await pumpEventQueue();
      await viewModel.loadMore();
      places
        ..requests.clear()
        ..onSearch = (_) async => page([landmark('castle')]);
      final loaders = <bool>[];
      viewModel.addListener(() => loaders.add(viewModel.isLoading));

      expect(await viewModel.refresh(language: 'ar'), isTrue);

      final request = places.requests.single;
      expect((request.search.city, request.category, request.offset),
          ('Tripoli', 'historical', 0));
      expect(shown(), ['castle']);
      expect(viewModel.hasMore, isFalse);
      expect(loaders, [false]);
    });

    test('without an answer keeps the landmarks', () async {
      await open(['arch']);
      places.onSearch = (_) => throw Exception('no connection');
      expect(await viewModel.refresh(language: 'ar'), isFalse);
      expect(shown(), ['arch']);
      expect(viewModel.hasError, isFalse);
    });

    test('recovers from an error', () async {
      places
        ..last = const AttractionSearch(city: 'Tripoli')
        ..onSearch = (_) => throw Exception('no connection');
      await viewModel.open(language: 'ar');
      expect(await viewModel.refresh(language: 'ar'), isFalse);
      expect(viewModel.hasError, isTrue);
      places.onSearch = (_) async => page([landmark('arch')]);
      expect(await viewModel.refresh(language: 'ar'), isTrue);
      expect(viewModel.hasError, isFalse);
      expect(shown(), ['arch']);
    });

    test('ends the loading of more landmarks', () async {
      await open(['arch']);
      final more = Completer<AttractionSearchPage>();
      places.onSearch = (_) => more.future;
      final loading = viewModel.loadMore();
      expect(viewModel.isLoadingMore, isTrue);
      places.onSearch = (_) async => page([landmark('castle')]);
      await viewModel.refresh(language: 'ar');
      expect(viewModel.isLoadingMore, isFalse);
      more.complete(page([landmark('late')]));
      await loading;
      expect(shown(), ['castle']);
    });

    test('gives way to a new search', () async {
      await open(['arch']);
      final slow = Completer<AttractionSearchPage>();
      places.onSearch = (_) => slow.future;
      final pulled = viewModel.refresh(language: 'ar');
      places.onSearch = (_) async => page([landmark('new')]);
      await viewModel.choose(suggestion('Sabha'), language: 'ar');
      slow.complete(page([landmark('old')]));
      expect(await pulled, isTrue);
      expect(shown(), ['new']);
    });

    test('reads the landmarks of all cities when nothing was searched for',
        () async {
      places.storedFeatured = [landmark('cyrene')];
      await viewModel.open(language: 'ar');
      places.storedFeatured = [landmark('ghat')];
      expect(await viewModel.refresh(language: 'ar'), isTrue);
      expect(places.requests, isEmpty);
      expect(shown(), ['ghat']);
      places.storedFeatured = null;
      expect(await viewModel.refresh(language: 'ar'), isFalse);
      expect(shown(), ['ghat']);
    });
  });

  group('the location turned on after the page opened', () {
    setUp(() async {
      places.storedFeatured = [landmark('cyrene')];
      await viewModel.open(language: 'ar');
      expect(shown(), ['cyrene']);
      places.onSearch = (_) async => page([landmark('arch')]);
    });

    test('shows the city of the customer after a pull', () async {
      places.here = placeIn('Misrata');
      final written = <String>[];
      final loaders = <bool>[];
      viewModel.addListener(() => loaders.add(viewModel.isLoading));

      expect(await viewModel.refresh(language: 'ar', onPlace: written.add),
          isTrue);

      expect(places.requests.single.search.city, 'Misrata');
      expect(shown(), ['arch']);
      expect(viewModel.hasSearched, isTrue);
      expect(written, ['Misrata']);
      expect(loaders, [false]);
      // Where the customer stands is not something they searched for.
      expect(places.remembered, isNull);
    });

    test('shows it without a pull too, once', () async {
      final written = <String>[];
      await viewModel.lookAgain(language: 'ar', onPlace: written.add);
      expect(shown(), ['cyrene'], reason: 'it is still off');

      places.here = placeIn('Misrata');
      await viewModel.lookAgain(language: 'ar', onPlace: written.add);
      expect(shown(), ['arch']);
      await viewModel.lookAgain(language: 'ar', onPlace: written.add);
      expect(written, ['Misrata']);
      expect(places.requests, hasLength(1));
    });

    test('is not asked for by a pull while it is off', () async {
      places.placeReads = 0;
      await viewModel.refresh(language: 'ar');
      expect(places.placeReads, 0);
      expect(shown(), ['cyrene']);
    });

    test('without an answer keeps the landmarks for the next pull', () async {
      places
        ..here = placeIn('Misrata')
        ..onSearch = (_) => throw Exception('no connection');
      expect(await viewModel.refresh(language: 'ar'), isFalse);
      expect(shown(), ['cyrene']);
      expect(viewModel.hasSearched, isFalse);

      places.onSearch = (_) async => page([landmark('arch')]);
      expect(await viewModel.refresh(language: 'ar'), isTrue);
      expect(shown(), ['arch']);
    });

    test('in a city without landmarks keeps the mix', () async {
      places
        ..here = placeIn('Nowhere')
        ..onSearch = (_) => throw const AttractionCityNotFoundException();
      expect(await viewModel.refresh(language: 'ar'), isTrue);
      expect(shown(), ['cyrene']);
      expect(viewModel.cityNotFound, isFalse);
    });

    test('leaves a search of the customer alone', () async {
      await viewModel.choose(suggestion('Sabha'), language: 'ar');
      places
        ..here = placeIn('Misrata')
        ..requests.clear();
      await viewModel.lookAgain(language: 'ar');
      expect(places.requests, isEmpty);
    });

    test('stays out of the way after the search was cleared', () async {
      viewModel.clear();
      places.here = placeIn('Misrata');
      await viewModel.refresh(language: 'ar');
      expect(places.requests, isEmpty);
      expect(shown(), ['cyrene']);
    });
  });
}
