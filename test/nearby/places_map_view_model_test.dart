import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:scoutly/core/constants/libya_scope.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/nearby/view_models/places_map_view_model.dart';
import 'package:scoutly/models/attraction_map_viewport.dart';
import 'package:scoutly/models/favorite_place.dart';
import 'package:scoutly/models/map_search_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

MapArea _area(double south, {double zoom = 12}) => (
      south: south,
      west: 20,
      north: south + 1,
      east: 21,
      zoom: zoom,
    );

void main() {
  late FakeNearbyRepository nearby;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FavoritesStore.instance.load();
    nearby = FakeNearbyRepository();
  });

  PlacesMapViewModel open({
    MapSearchResult? selected,
    List<MapSearchResult> places = const [],
  }) {
    final viewModel = PlacesMapViewModel(
        selectedPlace: selected, places: places, nearby: nearby);
    addTearDown(viewModel.dispose);
    return viewModel;
  }

  List<String> titles(PlacesMapViewModel viewModel) =>
      [for (final place in viewModel.visible) place.title];

  group('starts', () {
    test('at the chosen place, without asking for the position', () async {
      final viewModel = open(selected: place('grill'), places: [place('cafe')]);
      expect(viewModel.isLoading, isFalse);
      await viewModel.locate();

      expect(viewModel.center, const LatLng(32.1, 20.2));
      expect(nearby.calls, isEmpty);
    });

    test('at the customer when there are no places', () async {
      final viewModel = open();
      expect(viewModel.isLoading, isTrue);
      await viewModel.locate();

      expect(viewModel.isLoading, isFalse);
      expect(viewModel.center, const LatLng(32.1, 20.2));
      expect(viewModel.myLocation, viewModel.center);
    });

    test('in Tripoli when the customer is abroad', () async {
      nearby.here = positionAt(48.8, 2.3);
      final viewModel = open();
      await viewModel.locate();

      expect(viewModel.center, LibyaScope.defaultCenter);
      expect(viewModel.locationError, isNull);
    });

    test('in Tripoli when the position is not known, and says so', () async {
      nearby.here = null;
      final viewModel = open();
      await viewModel.locate();

      expect(viewModel.center, LibyaScope.defaultCenter);
      expect(viewModel.locationError, CurrentLocationError.permissionDenied);
    });

    test('nowhere when no place has a position', () {
      expect(open(places: [place('lost', latitude: null)]).center, isNull);
    });
  });

  group('layers', () {
    test('show one kind of place, and the map stays where it is', () {
      final viewModel = open(places: [
        place('grill'),
        place('cafe', category: 'cafe'),
        place('arch', category: 'landmark'),
        place('shop', category: 'shopping'),
      ]);
      expect(titles(viewModel), ['grill', 'cafe', 'arch']);

      viewModel.showLayer(MapLayer.cafes);
      expect(titles(viewModel), ['cafe']);
      viewModel.showLayer(MapLayer.attractions);
      expect(titles(viewModel), ['arch']);

      // Nothing is saved yet: the map must not close over it.
      viewModel.showLayer(MapLayer.favorites);
      expect(titles(viewModel), isEmpty);
      expect(viewModel.center, const LatLng(32.1, 20.2));
    });

    test('show a saved place once', () async {
      final viewModel = open(places: [place('grill')]);
      viewModel.toggleSaved(viewModel.visible.single);
      await FavoritesStore.instance.toggle(const FavoritePlace(
          id: 'home',
          title: 'Home',
          subtitle: '',
          type: 'hotel',
          latitude: 32,
          longitude: 20));
      await FavoritesStore.instance.toggle(const FavoritePlace(
          id: 'word', title: 'No position', subtitle: '', type: 'hotel'));
      await pumpEventQueue();

      expect(titles(viewModel), ['grill', 'Home']);
      expect(viewModel.isSaved(viewModel.visible.first), isTrue);

      viewModel.showLayer(MapLayer.favorites);
      // The newest saved place comes first.
      expect(titles(viewModel), ['Home', 'grill']);

      viewModel.toggleSaved(viewModel.visible.first);
      await pumpEventQueue();
      expect(titles(viewModel), ['grill']);
    });
  });

  group('landmarks', () {
    test('of the visible area join the places', () async {
      nearby.onLandmarks = (_) async => AttractionMapViewport(attractions: [
            landmarkAt('arch', 32.11, 20.21),
            landmarkAt('nowhere', 132, 20.21),
          ]);
      final viewModel = open(selected: place('grill'));
      await viewModel.show(_area(32), language: 'ar');

      expect(titles(viewModel), ['arch']);
      expect(viewModel.visible.single.layer, MapLayer.attractions);
      expect(nearby.calls, ['landmarks 32.0 ar']);
      viewModel.showLayer(MapLayer.cafes);
      expect(titles(viewModel), isEmpty);
    });

    test('are grouped from far away', () async {
      final far = landmarkAt('far', 32.11, 20.21);
      nearby.onLandmarks = (_) async => AttractionMapViewport(attractions: [
            far,
            landmarkAt('alone', 27, 14),
          ], clusters: [
            AttractionMapCluster(
                latitude: 32, longitude: 20, count: 7, places: [far]),
          ]);
      final viewModel = open(selected: place('grill'));

      await viewModel.show(_area(32, zoom: 6), language: 'ar');
      expect([for (final place in viewModel.visible) place.clusterCount],
          [7, null]);

      await viewModel.show(_area(32), language: 'ar');
      expect(titles(viewModel), ['far', 'alone']);
    });

    testWidgets('are read once the map rests', (tester) async {
      final viewModel = open(selected: place('grill'));
      viewModel.moved(_area(32), language: 'ar');
      await tester.pump(const Duration(milliseconds: 400));
      viewModel.moved(_area(33), language: 'ar');
      await tester.pump(const Duration(milliseconds: 400));
      expect(nearby.calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 200));
      expect(nearby.calls, ['landmarks 33.0 ar']);
    });

    test('are not read twice for the same area', () async {
      nearby.onLandmarks = (area) async => AttractionMapViewport(
          attractions: [landmarkAt('${area.south}', 32.11, 20.21)]);
      final viewModel = open(selected: place('grill'));
      await viewModel.show(_area(32), language: 'ar');
      await viewModel.show(_area(33), language: 'ar');
      await viewModel.show(_area(32), language: 'ar');

      expect(titles(viewModel), ['32.0']);
      expect(
          nearby.calls, ['landmarks 32.0 ar', 'landmarks 33.0 ar', 'cancel']);
    });

    test('that cannot be read are said to be missing', () async {
      nearby.onLandmarks = (_) async => throw Exception('no connection');
      final viewModel = open(selected: place('grill'));
      await viewModel.show(_area(32), language: 'ar');
      expect(viewModel.landmarksFailed, isTrue);

      nearby.onLandmarks =
          (_) async => const AttractionMapViewport(attractions: []);
      await viewModel.show(_area(32), language: 'ar');
      expect(viewModel.landmarksFailed, isFalse);
    });

    test('an area the customer left already is no failure', () async {
      final viewModel = open(selected: place('grill'));
      nearby.onLandmarks = (_) async =>
          AttractionMapViewport(attractions: [landmarkAt('arch', 32.1, 20.2)]);
      await viewModel.show(_area(32), language: 'ar');

      // Going back to a known area cancels the request for the new one.
      final cancelled = Completer<AttractionMapViewport>();
      nearby.onLandmarks = (_) => cancelled.future;
      final leaving = viewModel.show(_area(33), language: 'ar');
      await viewModel.show(_area(32), language: 'ar');
      cancelled.completeError(Exception('cancelled'));
      await leaving;

      expect(viewModel.landmarksFailed, isFalse);
      expect(titles(viewModel), ['arch']);
    });
  });
}
