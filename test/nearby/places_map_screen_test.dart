import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/nearby/view_models/places_map_view_model.dart';
import 'package:scoutly/features/nearby/views/places_map_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/attraction_map_viewport.dart';
import 'package:scoutly/models/favorite_place.dart';
import 'package:scoutly/models/map_search_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  late FakeNearbyRepository nearby;

  Future<void> open(WidgetTester tester,
      {MapSearchResult? selected,
      List<MapSearchResult> places = const []}) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: PlacesMapScreen(
        selectedPlace: selected,
        places: places,
        create: ({selectedPlace, places = const []}) => PlacesMapViewModel(
            selectedPlace: selectedPlace, places: places, nearby: nearby),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    nearby = FakeNearbyRepository();
  });

  testWidgets('loads attractions for the selected place viewport',
      (tester) async {
    final areas = <MapArea>[];
    nearby.onLandmarks = (area) async {
      areas.add(area);
      return const AttractionMapViewport(attractions: []);
    };
    await open(tester,
        selected: place('Leptis Magna', latitude: 32.638, longitude: 14.293));

    expect(find.text('Places Map'), findsOneWidget);
    final area = areas.single;
    expect(area.south, lessThan(32.638));
    expect(area.north, greaterThan(32.638));
    expect(area.zoom, 16);
    expect(nearby.calls.single, endsWith(' en'));
  });

  testWidgets('loads the landmarks around a customer with saved places',
      (tester) async {
    await FavoritesStore.instance.toggle(const FavoritePlace(
        id: 'home',
        title: 'Home',
        subtitle: '',
        type: 'hotel',
        latitude: 32,
        longitude: 20));
    addTearDown(() => FavoritesStore.instance.remove('home'));
    await open(tester);

    expect(nearby.calls.first, 'position');
    expect(nearby.calls.last, startsWith('landmarks '));
  });

  testWidgets('stays open over a layer without places', (tester) async {
    await open(tester, places: [place('grill')]);

    await tester.tap(find.text('Cafés').last);
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('Cafés'), findsOneWidget);
  });
}
