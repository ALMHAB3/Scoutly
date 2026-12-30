import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:scoutly/core/utils/google_maps_links.dart';
import 'package:scoutly/features/nearby/view_models/places_map_view_model.dart';
import 'package:scoutly/features/nearby/views/widgets/map_parts.dart';
import 'package:scoutly/features/transfers/views/widgets/taxi_route_map.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:scoutly/global_widgets/ui/numbered_route_map.dart';
import 'package:scoutly/global_widgets/ui/ui.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/map_search_result.dart';
// ignore_for_file: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Launcher extends UrlLauncherPlatform {
  final opened = <Uri>[];
  bool works = true;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(Uri.parse(url));
    return works;
  }
}

void main() {
  late _Launcher launcher;
  setUp(() => UrlLauncherPlatform.instance = launcher = _Launcher());

  Future<void> open(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester) async {
    await tester.tap(find.text('اعرض على Google Maps'));
    await tester.pumpAndSettle();
  }

  test('a route passes the stops in order and starts where asked', () {
    const a = (latitude: 32.1, longitude: 15.1);
    const b = (latitude: 32.2, longitude: 15.2);
    const c = (latitude: 32.3, longitude: 15.3);
    expect(googleMapsRoute([]), isNull);
    expect(googleMapsRoute([a])!.queryParameters,
        {'api': '1', 'destination': '32.1,15.1', 'travelmode': 'driving'});
    expect(googleMapsRoute([a, b, c])!.queryParameters, {
      'api': '1',
      'destination': '32.3,15.3',
      'waypoints': '32.1,15.1|32.2,15.2',
      'travelmode': 'driving',
    });
    expect(
        googleMapsRoute([b], from: a)!.queryParameters['origin'], '32.1,15.1');
  });

  testWidgets('a stop of a route map opens in Google Maps', (tester) async {
    await open(
      tester,
      NumberedRouteMap(
        showTiles: false,
        routeLoader: (_) async => null,
        points: const [
          RoutePoint(number: 1, name: 'أ', position: LatLng(32.37, 15.09)),
          RoutePoint(number: 2, name: 'ب', position: LatLng(32.39, 15.11)),
        ],
      ),
    );
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    await show(tester);
    expect(launcher.opened.single.path, '/maps/search/');
    expect(launcher.opened.single.queryParameters['query'], '32.39,15.11');
  });

  testWidgets('the place sheet, the small map and the taxi pins do too',
      (tester) async {
    const place = MapSearchResult(
        title: 'قلعة',
        address: '',
        category: 'landmark',
        latitude: 32.5,
        longitude: 13.5);
    final map = PlacesMapViewModel(places: [place]);
    addTearDown(map.dispose);
    await open(
      tester,
      MapPlaceSheet(
          place: map.markerOf(place), isSaved: false, onToggleSaved: () {}),
    );
    await show(tester);
    expect(launcher.opened.last.queryParameters['query'], '32.5,13.5');

    await open(tester,
        const AppPlaceMap(latitude: 32.6, longitude: 13.6, address: ''));
    await show(tester);
    expect(launcher.opened.last.queryParameters['query'], '32.6,13.6');

    var chosen = 0;
    await open(
      tester,
      TaxiRouteMap(
        map: MapController(),
        from: null,
        to: const LatLng(32.7, 13.7),
        onReady: () {},
        onTap: (_) => chosen++,
        showTiles: false,
      ),
    );
    await tester.tap(find.byIcon(Icons.location_on_rounded));
    await tester.pumpAndSettle();
    await show(tester);
    expect(launcher.opened.last.queryParameters['query'], '32.7,13.7');
    expect(chosen, 0);
  });

  testWidgets('says so when no maps app can be opened', (tester) async {
    launcher.works = false;
    await open(tester,
        const GoogleMapsButton(place: (latitude: 32.0, longitude: 13.0)));
    await show(tester);
    expect(find.text('تعذّر فتح تطبيق الخرائط.'), findsWidgets);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });
}
