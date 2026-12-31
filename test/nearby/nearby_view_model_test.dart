import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/nearby/view_models/nearby_view_model.dart';
import 'package:scoutly/models/map_search_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  late FakeNearbyRepository nearby;
  late NearbyViewModel viewModel;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    nearby = FakeNearbyRepository();
    viewModel = NearbyViewModel(nearby: nearby);
  });
  tearDown(() => viewModel.dispose());

  List<String> shown() => [for (final place in viewModel.places) place.title];

  test('reads what is around the customer in the language of the app',
      () async {
    viewModel.useLanguage('ar');
    expect(viewModel.isLoading, isTrue);
    await pumpEventQueue();

    expect(viewModel.isLoading, isFalse);
    expect(shown(), ['restaurant 1', 'cafe 1', 'attraction 1', 'landmark 1']);
    expect(nearby.calls, [
      'position',
      'restaurant 32.1,20.2 ar',
      'cafe 32.1,20.2 ar',
      'attraction 32.1,20.2 ar',
      'landmark 32.1,20.2 ar',
    ]);
  });

  test('reads the places again when the language changes, not the position',
      () async {
    viewModel.useLanguage('ar');
    await pumpEventQueue();
    nearby.calls.clear();

    viewModel.useLanguage('ar');
    viewModel.useLanguage('en_US');
    await pumpEventQueue();

    expect(nearby.calls, hasLength(4));
    expect(nearby.calls.first, 'restaurant 32.1,20.2 en');
  });

  test('an answer in the old language does not replace the new one', () async {
    final late = Completer<ApiResult<List<MapSearchResult>>>();
    viewModel.useLanguage('ar');
    await pumpEventQueue();
    nearby.onPlaces = (_) => late.future;
    viewModel.useLanguage('en');
    nearby.onPlaces = (category) async =>
        ApiResult.success([place('عربي', category: category)]);
    viewModel.useLanguage('ar');
    await pumpEventQueue();

    late.complete(ApiResult.success([place('English')]));
    await pumpEventQueue();

    expect(shown().toSet(), {'عربي'});
    expect(viewModel.isLoading, isFalse);
  });

  test('says why the position is not known', () async {
    nearby.here = null;
    viewModel.useLanguage('ar');
    await pumpEventQueue();

    expect(viewModel.locationError, CurrentLocationError.permissionDenied);
    expect(shown(), isEmpty);
    expect(nearby.calls, ['position']);

    nearby.here = positionAt(32.9, 13.2);
    await viewModel.reload();
    expect(viewModel.locationError, isNull);
    expect(shown(), hasLength(4));
  });

  test('shows the places that were found next to an error', () async {
    nearby.onPlaces = (category) async => category == 'cafe'
        ? ApiResult.failure('refused')
        : ApiResult.success([place(category, category: category)]);
    viewModel.useLanguage('ar');
    await pumpEventQueue();

    expect(viewModel.placesFailed, isTrue);
    expect(shown(), ['restaurant', 'attraction', 'landmark']);
  });

  testWidgets('gives up after a while', (tester) async {
    nearby.onPlaces =
        (_) => Completer<ApiResult<List<MapSearchResult>>>().future;
    viewModel.useLanguage('ar');
    await tester.pump(const Duration(seconds: 19));

    expect(viewModel.placesFailed, isTrue);
    expect(viewModel.isLoading, isFalse);
  });

  test('leaves out places without a position', () async {
    nearby.onPlaces = (category) async =>
        ApiResult.success([place('lost', latitude: null), place('here')]);
    viewModel.useLanguage('ar');
    await pumpEventQueue();

    expect(viewModel.allPlaces.map((place) => place.title).toSet(), {'here'});
  });

  test('filters by category and by name or address', () async {
    viewModel.useLanguage('ar');
    await pumpEventQueue();

    viewModel.setFilter(NearbyFilter.cafe);
    expect(shown(), ['cafe 1']);
    viewModel.search('RESTAURANT');
    expect(shown(), isEmpty);
    viewModel.setFilter(NearbyFilter.all);
    expect(shown(), ['restaurant 1']);
    viewModel.search('1 street');
    expect(shown(), hasLength(4));
    expect(viewModel.allPlaces, hasLength(4));
  });

  test('saves a place and removes it again', () async {
    final cafe = place('cafe', category: 'cafe');
    expect(viewModel.isSaved(cafe), isFalse);

    viewModel.toggleSaved(cafe);
    await pumpEventQueue();
    expect(viewModel.isSaved(cafe), isTrue);
    expect(FavoritesStore.instance.all.any((saved) => saved.title == 'cafe'),
        isTrue);

    viewModel.toggleSaved(cafe);
    await pumpEventQueue();
    expect(viewModel.isSaved(cafe), isFalse);
  });

  group('a pull', () {
    setUp(() async {
      viewModel.useLanguage('ar');
      await pumpEventQueue();
      nearby.calls.clear();
    });

    test('reads the position and the places without a loader', () async {
      final loaders = <bool>[];
      viewModel.addListener(() => loaders.add(viewModel.isLoading));
      nearby.here = positionAt(32.5, 20.5);
      nearby.onPlaces = (category) async =>
          ApiResult.success([place('new $category', category: category)]);
      await viewModel.refresh();
      expect(nearby.calls.take(2), ['position', 'restaurant 32.5,20.5 ar']);
      expect(shown().first, 'new restaurant');
      expect(loaders, everyElement(isFalse));
    });

    test('without an answer keeps the places and says so', () async {
      nearby.onPlaces = (_) async => ApiResult.failure('offline');
      await viewModel.refresh();
      expect(shown(), hasLength(4));
      expect(viewModel.placesFailed, isTrue);
      nearby.onPlaces =
          (category) async => ApiResult.success([place('b $category')]);
      await viewModel.refresh();
      expect(viewModel.placesFailed, isFalse);
    });

    test('without a position keeps the places and says why', () async {
      nearby.here = null;
      await viewModel.refresh();
      expect(shown(), hasLength(4));
      expect(viewModel.locationError, CurrentLocationError.permissionDenied);
    });
  });

  group('back from the settings', () {
    test('shows the places once the location is on', () async {
      final here = nearby.here;
      nearby.here = null;
      viewModel.useLanguage('ar');
      await pumpEventQueue();
      nearby.calls.clear();

      await viewModel.lookAgain();
      expect(nearby.calls, isEmpty, reason: 'it is still off');

      nearby.here = here;
      await viewModel.lookAgain();
      expect(viewModel.locationError, isNull);
      expect(viewModel.places, isNotEmpty);

      nearby.calls.clear();
      await viewModel.lookAgain();
      expect(nearby.calls, isEmpty, reason: 'nothing changed since');
    });

    test('keeps the places that are shown until the new ones', () async {
      viewModel.useLanguage('ar');
      await pumpEventQueue();
      final here = nearby.here;
      nearby.here = null;
      await viewModel.refresh();
      nearby.here = here;
      final loaders = <bool>[];
      viewModel.addListener(() => loaders.add(viewModel.isLoading));
      await viewModel.lookAgain();
      expect(viewModel.locationError, isNull);
      expect(loaders, everyElement(isFalse));
    });
  });
}
