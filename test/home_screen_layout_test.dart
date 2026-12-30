import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/home/presentation/screens/home_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/routes/app_routes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  ApiService.instance.init();

  testWidgets('home destinations swap and the offers section is scrollable',
      (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomeScreen(locationService: _UnavailableLocationService()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.text('MRA').first, findsOneWidget);
    expect(find.text('MJI').first, findsOneWidget);
    expect(
      tester.getTopLeft(find.text('MRA').first).dy,
      lessThan(tester.getTopLeft(find.text('MJI').first).dy),
    );

    await tester.tap(find.byIcon(Icons.swap_vert_rounded));
    await tester.pump();
    expect(
      tester.getTopLeft(find.text('MJI').first).dy,
      lessThan(tester.getTopLeft(find.text('MRA').first).dy),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(HomeScreen)));
    expect(find.text(l10n.popular), findsNothing);
    expect(find.text('Indonesia AirAsia'), findsNothing);
    expect(find.text(l10n.homeMonuments), findsOneWidget);
    final offersHeader = find.text(l10n.homeOffers);
    await tester.ensureVisible(offersHeader);
    await tester.pump();
    expect(offersHeader, findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);
  });

  testWidgets('a traveler in Tripoli does not start with Tripoli to Tripoli',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomeScreen(locationService: _TripoliLocationService()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('MJI'), findsOneWidget);
    expect(find.text('BEN'), findsOneWidget);
    expect(find.text('MRA'), findsNothing);
  });

  testWidgets('the trip planner opens from above the landmarks on Home',
      (tester) async {
    String? opened;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const HomeScreen(locationService: _UnavailableLocationService()),
        onGenerateRoute: (settings) {
          opened = settings.name;
          return MaterialPageRoute(builder: (_) => const SizedBox());
        },
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final l10n = AppLocalizations.of(tester.element(find.byType(HomeScreen)));
    final card = find.text(l10n.planTripTitle);
    await tester.ensureVisible(card);
    await tester.pump();

    expect(tester.getTopLeft(card).dy,
        lessThan(tester.getTopLeft(find.text(l10n.homeMonuments)).dy));
    expect(tester.getTopLeft(card).dy,
        greaterThan(tester.getTopLeft(find.text(l10n.quickActionHotels)).dy));
    await tester.tap(card);
    await tester.pump();
    expect(opened, AppRoutes.planTrip);
  });

  testWidgets('opening home without location access shows no error message',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomeScreen(locationService: _UnavailableLocationService()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final l10n = AppLocalizations.of(tester.element(find.byType(HomeScreen)));
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text(l10n.nearbyLocationPermissionDenied), findsNothing);
    expect(find.text('MRA').first, findsOneWidget);
  });

  testWidgets(
      'home flight card edits airports and trip type; no passenger/class fields',
      (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomeScreen(locationService: _UnavailableLocationService()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final l10n = AppLocalizations.of(tester.element(find.byType(HomeScreen)));

    await tester.tap(find.text('MRA').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'MRA');
    await tester.pump();
    await tester.tap(find.text('Misrata · Libya [MRA]'));
    await tester.pumpAndSettle();
    expect(find.text('MRA').first, findsOneWidget);

    await tester.tap(find.text(l10n.oneWay));
    await tester.pump();
    expect(find.text('—'), findsOneWidget);

    // Passengers and class are chosen in Trip Details after picking a
    // flight; the search card no longer shows them.
    expect(find.text(l10n.passengers), findsNothing);
    expect(find.text(l10n.travelClass), findsNothing);
    expect(find.text(l10n.searchFlightsBtn), findsOneWidget);
  });

  testWidgets('home hotel and car actions open searches; taxi is coming soon',
      (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    RouteSettings? lastRoute;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const HomeScreen(locationService: _UnavailableLocationService()),
        onGenerateRoute: (settings) {
          lastRoute = settings;
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Return'),
              ),
            ),
          );
        },
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final l10n = AppLocalizations.of(tester.element(find.byType(HomeScreen)));

    // The fact bubble floats over the page; close it so it covers no button.
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text(l10n.quickActionHotels));
    await tester.pump();
    await tester.tap(find.text(l10n.quickActionHotels));
    await tester.pumpAndSettle();
    expect(lastRoute?.name, AppRoutes.hotelSearch);
    expect(lastRoute?.arguments, isNull);

    await tester.tap(find.text('Return'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(l10n.quickActionCars));
    await tester.pump();
    await tester.tap(find.text(l10n.quickActionCars));
    await tester.pumpAndSettle();
    expect(lastRoute?.name, AppRoutes.carRental);
    expect(lastRoute?.arguments, isNull);

    await tester.tap(find.text('Return'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(l10n.quickActionTransfers));
    await tester.pump();
    await tester.tap(find.text(l10n.quickActionTransfers));
    await tester.pumpAndSettle();
    expect(lastRoute?.name, AppRoutes.carRental,
        reason: 'taxi is coming soon and must not open');
    expect(find.byKey(const ValueKey('coming-soon-badge')), findsOneWidget);
    expect(find.text(l10n.comingSoon), findsOneWidget);
  });
}

class _UnavailableLocationService extends CurrentLocationService {
  const _UnavailableLocationService();

  @override
  Future<Position> getPosition() async {
    throw const CurrentLocationException(CurrentLocationError.permissionDenied);
  }
}

class _TripoliLocationService extends CurrentLocationService {
  const _TripoliLocationService();

  @override
  Future<Position> getPosition() async => Position(
        latitude: 32.8872,
        longitude: 13.1913,
        timestamp: DateTime(2026),
        accuracy: 1,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
}
