import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/attractions/logic/attractions_controller.dart';
import 'package:scoutly/features/attractions/presentation/attraction_category.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:scoutly/models/attraction_place_suggestion.dart';
import 'package:scoutly/models/attraction_search_page.dart';

void main() {
  test('debounces place suggestions and ignores an older query', () async {
    var suggestionRequests = 0;
    final controller = AttractionsController(
      searchSuggestions: (query, {language}) async {
        suggestionRequests++;
        return [
          AttractionPlaceSuggestion(
            label: query,
            city: query,
            country: 'Libya',
            countryCode: 'ly',
            resultType: 'city',
          ),
        ];
      },
    );

    final oldSuggestions = controller.suggestionsFor('Tr', language: 'en');
    final latestSuggestions =
        controller.suggestionsFor('Tripoli', language: 'en');
    expect(await oldSuggestions, isEmpty);
    expect((await latestSuggestions).single.label, 'Tripoli');
    expect(suggestionRequests, 1);
    controller.dispose();
  });

  test('clearing a destination invalidates pending data and resets errors',
      () async {
    SharedPreferences.setMockInitialValues({});
    final controller = AttractionsController(
      searchAttractions: ({
        required String city,
        String? country,
        String? language,
      }) async =>
          [_place(id: 'paris-place', category: 'historical')],
    );

    await controller.load(city: 'Paris', country: 'fr');
    expect(controller.results, hasLength(1));

    controller.clearSearch();

    expect(controller.results, isEmpty);
    expect(controller.searchQuery, isEmpty);
    expect(controller.hasError, isFalse);
    expect(controller.cityNotFound, isFalse);
    expect(controller.isLoading, isFalse);
    expect(controller.hasMore, isFalse);
    controller.dispose();
  });

  test('markets are listed and stay under the landmarks filter', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = AttractionsController(
      searchAttractions: ({
        required String city,
        String? country,
        String? language,
      }) async =>
          [
        _place(id: 'souq', category: 'market'),
        _place(id: 'mosque', category: 'architecture'),
      ],
    );

    await controller.load(city: 'Misrata', country: 'ly');
    expect(controller.results, hasLength(2));
    controller.setCategory('landmark');
    expect(controller.results.map((place) => place.id), ['souq']);
    controller.dispose();
  });

  test('parks are listed, named and found under their own filter', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = AttractionsController(
      searchAttractions: ({
        required String city,
        String? country,
        String? language,
      }) async =>
          [
        _place(id: 'hilal', category: 'park'),
        _place(id: 'flagpole', category: 'landmark'),
      ],
    );

    await controller.load(city: 'Misrata', country: 'ly');
    expect(controller.results, hasLength(2));
    expect(AttractionsController.categories, contains('park'));
    controller.setCategory('park');
    expect(controller.results.map((place) => place.id), ['hilal']);
    controller.setCategory('landmark');
    expect(controller.results.map((place) => place.id), ['flagpole']);
    controller.dispose();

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

  test('search reports a place that Geoapify could not resolve', () async {
    final controller = AttractionsController(
      searchSuggestions: (query, {language}) async => const [],
      searchAttractions: ({
        required String city,
        String? country,
        String? language,
      }) async {
        throw const AttractionCityNotFoundException();
      },
    );

    await controller.searchPlace('No Such Place');

    expect(controller.cityNotFound, isTrue);
    expect(controller.isLoading, isFalse);
    expect(controller.results, isEmpty);
    controller.dispose();
  });

  test('search submits the typed place when no suggestion matches', () async {
    SharedPreferences.setMockInitialValues({});
    String? searchedCity;
    final controller = AttractionsController(
      searchSuggestions: (query, {language}) async => const [],
      searchAttractions: ({
        required String city,
        String? country,
        String? language,
      }) async {
        searchedCity = city;
        return [_place(id: 'tripoli-landmark', category: 'historical')];
      },
    );

    await controller.searchPlace('  Tripoli  ');

    expect(searchedCity, 'Tripoli');
    expect(controller.results.single.id, 'tripoli-landmark');
    expect(controller.isLoading, isFalse);
    controller.dispose();
  });

  test('only country-type suggestions trigger country searches', () async {
    String? searchedCity;
    String? searchedCountry;
    final controller = AttractionsController(
      searchAttractions: ({
        required String city,
        String? country,
        String? language,
      }) async {
        searchedCity = city;
        searchedCountry = country;
        return [_place(id: 'verified', category: 'historical')];
      },
    );
    const city = AttractionPlaceSuggestion(
      label: 'Tripoli, Iowa, United States',
      city: '',
      country: 'United States',
      countryCode: 'us',
      resultType: 'city',
    );
    const country = AttractionPlaceSuggestion(
      label: 'Libya',
      city: '',
      country: 'Libya',
      countryCode: 'ly',
      resultType: 'country',
    );

    await controller.loadSuggestion(city);
    expect(searchedCity, city.label);
    expect(searchedCountry, 'us');

    await controller.loadSuggestion(country);
    expect(searchedCity, '');
    expect(searchedCountry, 'ly');
    controller.dispose();
  });

  test('last successful place is used when location is unavailable', () async {
    SharedPreferences.setMockInitialValues({
      'attraction_last_city': 'Rabat',
      'attraction_last_country': 'ma',
      'attraction_last_display': 'Rabat, Morocco',
      'attraction_last_is_search': true,
    });
    String? searchedCity;
    String? searchedCountry;
    final controller = AttractionsController(
      loadCurrentPlace: () async {
        throw const CurrentLocationException(
            CurrentLocationError.permissionDenied);
      },
      searchAttractions: ({
        required String city,
        String? country,
        String? language,
      }) async {
        searchedCity = city;
        searchedCountry = country;
        return [_place(id: 'kasbah', category: 'historical')];
      },
    );

    final display = await controller.loadDefault();

    expect(display, 'Rabat, Morocco');
    expect(searchedCity, 'Rabat');
    expect(searchedCountry, 'ma');
    expect(controller.results.single.id, 'kasbah');
    controller.dispose();
  });

  test('a destination stored from a trip by an earlier version is ignored',
      () async {
    SharedPreferences.setMockInitialValues({
      'attraction_last_city': 'Benghazi',
      'attraction_last_country': 'ly',
      'attraction_last_display': 'Benghazi',
    });
    final searched = <String>[];
    final controller = AttractionsController(
      loadCurrentPlace: () async => throw const CurrentLocationException(
          CurrentLocationError.permissionDenied),
      loadFeatured: () async => [_place(id: 'ghirza', category: 'historical')],
      searchAttractions: ({
        required String city,
        String? country,
        String? language,
      }) async {
        searched.add(city);
        return const [];
      },
    );

    expect(await controller.loadDefault(), isNull);
    expect(searched, isEmpty);
    expect(controller.results.single.id, 'ghirza');
    controller.dispose();
  });

  test('selected place coordinates and bounds reach the search request',
      () async {
    double? searchedLatitude;
    double? searchedLongitude;
    double? searchedSouth;
    String? searchedPlaceId;
    final controller = AttractionsController(
      searchPage: ({
        required String city,
        String? category,
        String? country,
        String? language,
        double? latitude,
        double? longitude,
        double? south,
        double? west,
        double? north,
        double? east,
        String? placeId,
        String? query,
        int limit = 40,
        int offset = 0,
      }) async {
        searchedLatitude = latitude;
        searchedLongitude = longitude;
        searchedSouth = south;
        searchedPlaceId = placeId;
        return AttractionSearchPage(
          attractions: [_place(id: 'museum', category: 'museum')],
          totalCount: 1,
          hasMore: false,
        );
      },
    );

    await controller.loadSuggestion(const AttractionPlaceSuggestion(
      label: 'Museum, Rome',
      city: 'Rome',
      country: 'Italy',
      countryCode: 'it',
      resultType: 'city',
      placeId: 'geo-place-1',
      latitude: 41.9,
      longitude: 12.5,
      south: 41.8,
      west: 12.4,
      north: 42.0,
      east: 12.6,
    ));

    expect(searchedLatitude, 41.9);
    expect(searchedLongitude, 12.5);
    expect(searchedSouth, 41.8);
    expect(searchedPlaceId, 'geo-place-1');
    controller.dispose();
  });

  test('a chosen or typed landmark is sent to the server by name', () async {
    SharedPreferences.setMockInitialValues({});
    final queries = <String?>[];
    final controller = AttractionsController(
      searchSuggestions: (query, {language}) async => const [],
      searchPage: ({
        required String city,
        String? category,
        String? country,
        String? language,
        double? latitude,
        double? longitude,
        double? south,
        double? west,
        double? north,
        double? east,
        String? placeId,
        String? query,
        int limit = 40,
        int offset = 0,
      }) async {
        queries.add(query);
        return const AttractionSearchPage(
            attractions: [], totalCount: 0, hasMore: false);
      },
    );
    AttractionPlaceSuggestion suggestion(String label, String type) =>
        AttractionPlaceSuggestion(
          label: label,
          city: 'الخمس',
          country: 'ليبيا',
          countryCode: 'LY',
          resultType: type,
        );

    await controller.loadSuggestion(suggestion('لبدة الكبرى', 'landmark'));
    await controller.loadSuggestion(suggestion('الخمس', 'city'));
    await controller.searchPlace('قوس ماركوس');

    expect(queries, ['لبدة الكبرى', null, 'قوس ماركوس']);
    controller.dispose();
  });

  test('without a known place the screen opens on places from all cities',
      () async {
    SharedPreferences.setMockInitialValues({});
    final controller = AttractionsController(
      loadCurrentPlace: () async => throw const CurrentLocationException(
          CurrentLocationError.permissionDenied),
      loadFeatured: () async => [
        _place(id: 'cyrene', category: 'historical'),
        _place(id: 'shop', category: 'shopping'),
      ],
    );

    expect(await controller.loadDefault(), isNull);

    expect(controller.results.map((place) => place.id), ['cyrene']);
    expect(controller.isLoading, isFalse);
    controller.dispose();
  });

  test('loads the next verified landmark page when more results exist',
      () async {
    final requestedOffsets = <int>[];
    final controller = AttractionsController(
      searchPage: ({
        required String city,
        String? category,
        String? country,
        String? language,
        double? latitude,
        double? longitude,
        double? south,
        double? west,
        double? north,
        double? east,
        String? placeId,
        String? query,
        int limit = 40,
        int offset = 0,
      }) async {
        requestedOffsets.add(offset);
        if (offset == 0) {
          return AttractionSearchPage(
            attractions: List.generate(
              40,
              (index) => _place(id: 'landmark-$index', category: 'historical'),
            ),
            totalCount: 41,
            hasMore: true,
          );
        }
        return AttractionSearchPage(
          attractions: [_place(id: 'landmark-40', category: 'historical')],
          totalCount: 41,
          hasMore: false,
        );
      },
    );

    await controller.load(city: 'Rome');
    await controller.loadMore();

    expect(requestedOffsets, [0, 40]);
    expect(controller.results, hasLength(41));
    expect(controller.hasMore, isFalse);
    controller.dispose();
  });

  test('chips filter allowed places and exclude generic records', () async {
    final controller = AttractionsController(
      searchAttractions: ({
        required String city,
        String? country,
        String? language,
      }) async =>
          [
        _place(id: 'landmark', category: 'historical'),
        _place(id: 'beach', category: 'beach'),
        _place(id: 'cafe', category: 'cafe'),
        _place(id: 'market', category: 'shopping'),
      ],
    );

    await controller.load(city: 'Tripoli', country: 'ly');
    expect(
      controller.results.map((place) => place.id),
      ['landmark', 'beach'],
    );
    controller.setCategory('beach');
    expect(controller.results.map((place) => place.id), ['beach']);
    controller.dispose();
  });
}

AttractionModel _place({required String id, required String category}) =>
    AttractionModel(
      id: id,
      name: id,
      city: 'Tripoli',
      country: 'Libya',
      description: '',
      category: category,
      rating: 0,
      reviewCount: 0,
      latitude: 32.8,
      longitude: 13.2,
      tags: const [],
    );
