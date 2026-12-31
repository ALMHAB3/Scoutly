import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/attractions/view_models/attractions_view_model.dart';
import 'package:scoutly/features/attractions/views/attractions_screen.dart';
import 'package:scoutly/features/attractions/views/widgets/attraction_card.dart';
import 'package:scoutly/features/car_rental/view_models/cars_view_model.dart';
import 'package:scoutly/features/car_rental/views/car_labels.dart';
import 'package:scoutly/features/car_rental/views/car_rental_screen.dart';
import 'package:scoutly/features/car_rental/views/widgets/car_card.dart';
import 'package:scoutly/features/nearby/view_models/nearby_view_model.dart';
import 'package:scoutly/features/nearby/view_models/places_map_view_model.dart';
import 'package:scoutly/features/nearby/views/nearby_screen.dart';
import 'package:scoutly/features/nearby/views/places_map_screen.dart';
import 'package:scoutly/features/nearby/views/widgets/nearby_errors.dart';
import 'package:scoutly/features/nearby/views/widgets/nearby_place_card.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/l10n/app_localizations_en.dart';
import 'package:scoutly/models/attraction_map_viewport.dart';
import 'package:scoutly/models/map_search_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attractions/fakes.dart' as attractions;
import 'car_rental/fakes.dart' as cars;
import 'nearby/fakes.dart' as nearby;
import 'phone_location.dart';
import 'pull.dart';

/// The customer opens a page without the location, turns it on in the settings
/// of the phone and comes back.
void main() {
  final en = AppLocalizationsEn();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(800, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: page,
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> comeBack(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the places nearby show up', (tester) async {
    final fake = nearby.FakeNearbyRepository();
    final here = fake.here;
    fake.here = null;
    await show(
        tester, NearbyScreen(create: () => NearbyViewModel(nearby: fake)));
    await comeBack(tester);
    expect(find.byType(NearbyLocationProblem), findsOneWidget,
        reason: 'it is still off');

    fake.here = here;
    await comeBack(tester);
    expect(find.byType(NearbyLocationProblem), findsNothing);
    expect(find.byType(NearbyPlaceCard), findsWidgets);
  });

  testWidgets('the cars of the city show up', (tester) async {
    final fake = cars.FakeCarsRepository()
      ..locationError = CurrentLocationError.permissionDenied;
    await show(
        tester, CarRentalScreen(create: () => CarsViewModel(cars: fake)));
    expect(find.byType(CarCard), findsNothing);
    expect(find.text(CarLabels(en).enableLocation), findsOneWidget);

    fake.locationError = null;
    await comeBack(tester);
    expect(find.byType(CarCard), findsOneWidget);
  });

  testWidgets('the map goes to the customer', (tester) async {
    final areas = <double>[];
    final fake = nearby.FakeNearbyRepository()
      ..here = null
      ..onLandmarks = (area) async {
        areas.add((area.south + area.north) / 2);
        return const AttractionMapViewport(attractions: []);
      };
    await show(
      tester,
      PlacesMapScreen(
        create: ({selectedPlace, places = const <MapSearchResult>[]}) =>
            PlacesMapViewModel(
                selectedPlace: selectedPlace, places: places, nearby: fake),
      ),
    );
    const note = 'Location unavailable - showing Tripoli';
    expect(find.text(note), findsOneWidget);

    const benghazi = LatLng(32.1, 20.2);
    fake.here = nearby.positionAt(benghazi.latitude, benghazi.longitude);
    await comeBack(tester);
    expect(find.text(note), findsNothing);
    expect(areas.last, closeTo(benghazi.latitude, .1));
  });

  group('the landmarks of the city', () {
    late attractions.FakeAttractionsRepository fake;

    Future<void> open(WidgetTester tester) async {
      fake = attractions.FakeAttractionsRepository()
        ..storedFeatured = [attractions.landmark('cyrene')]
        ..onSearch =
            (_) async => attractions.page([attractions.landmark('arch')]);
      await show(tester,
          AttractionsScreen(create: () => AttractionsViewModel(places: fake)));
    }

    List<String> shown(WidgetTester tester) => [
          for (final card
              in tester.widgetList<AttractionCard>(find.byType(AttractionCard)))
            card.attraction.id,
        ];
    String typed(WidgetTester tester) => tester
        .widget<EditableText>(find.byType(EditableText).first)
        .controller
        .text;

    testWidgets('show up', (tester) async {
      await open(tester);
      expect(shown(tester), ['cyrene']);
      fake.here = attractions.placeIn('Misrata');
      await comeBack(tester);
      expect(shown(tester), ['arch']);
      expect(typed(tester), 'Misrata');
    });

    testWidgets('show up after a pull', (tester) async {
      await open(tester);
      fake.here = attractions.placeIn('Misrata');
      await pullDown(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(shown(tester), ['arch']);
      expect(typed(tester), 'Misrata');
    });

    testWidgets('wait while the customer is typing', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(EditableText).first, 'S');
      fake.here = attractions.placeIn('Misrata');
      await comeBack(tester);
      expect(typed(tester), 'S');
      expect(shown(tester), ['cyrene']);
    });
  });

  group('the button opens the settings that help', () {
    late PhoneLocation phone;
    setUp(() => phone = PhoneLocation.install());

    for (final (error, settings) in [
      (CurrentLocationError.serviceDisabled, 'location settings'),
      (CurrentLocationError.permissionDeniedForever, 'app settings'),
    ]) {
      testWidgets('nearby, after ${error.name}', (tester) async {
        for (final compact in [false, true]) {
          phone.calls.clear();
          await show(
              tester,
              Scaffold(
                  body: NearbyLocationProblem(error: error, compact: compact)));
          await tester.tap(find.text(en.openSettings));
          expect(phone.calls, [settings]);
        }
      });

      testWidgets('for cars, after ${error.name}', (tester) async {
        final fake = cars.FakeCarsRepository()..locationError = error;
        await show(
            tester, CarRentalScreen(create: () => CarsViewModel(cars: fake)));
        await tester.tap(find.text(en.openSettings));
        expect(phone.calls, [settings]);
      });
    }
  });
}
