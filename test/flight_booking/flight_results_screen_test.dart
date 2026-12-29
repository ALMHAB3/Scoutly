import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_results_view_model.dart';
import 'package:scoutly/features/flight_booking/views/flight_results_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/flight_search.dart';
import 'package:scoutly/routes/app_routes.dart';

import 'details_page.dart';
import 'fakes.dart';

void main() {
  late FakeFlightsRepository flights;
  late List<RouteSettings> opened;

  setUp(() async {
    await setProfileCurrency('USD');
    flights = FakeFlightsRepository()
      ..onSearch = (_) async => (flights: [_flight()], isPartial: false);
    opened = [];
  });

  Widget page({Locale locale = const Locale('en')}) => MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        onGenerateRoute: (settings) {
          opened.add(settings);
          return MaterialPageRoute(
              builder: (_) => Scaffold(body: Text('${settings.name}')));
        },
        home: FlightResultsScreen(
          search: _search(),
          create: (search) => FlightResultsViewModel(search, flights: flights),
        ),
      );

  testWidgets('shows the route, seven days and the tickets', (tester) async {
    usePhoneViewport(tester, width: 360, height: 800);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    expect(find.text('Select Flight'), findsOneWidget);
    expect(find.text('MJI'), findsWidgets);
    expect(find.text('CAI'), findsWidgets);
    expect(find.text('Flight Date'), findsOneWidget);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('1 airline'), findsOneWidget);
    // The class is chosen on the next page.
    expect(find.text('Economy'), findsNothing);
    expect(find.text('CLASS'), findsNothing);
    expect(find.text('Scoutly Air'), findsOneWidget);
    expect(find.text('ZA 204'), findsOneWidget);
    expect(find.text('FLIGHT NUMBER'), findsOneWidget);
    expect(find.text('SEATS'), findsOneWidget);
    expect(find.text('\$146.40'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('flight-date-2026-11-18')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens the chosen flight with its search', (tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scoutly Air'));
    await tester.pumpAndSettle();

    expect(opened.single.name, AppRoutes.flightBooking);
    final choice = opened.single.arguments! as FlightChoice;
    expect(choice.flight.id, 'flight-1');
    expect(choice.search.destinationCode, 'CAI');
  });

  testWidgets('a full flight cannot be opened', (tester) async {
    flights.onSearch =
        (_) async => (flights: [_flight(seats: 0)], isPartial: false);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scoutly Air'));
    await tester.pumpAndSettle();

    expect(opened, isEmpty);
  });

  testWidgets('shows empty tickets while it searches', (tester) async {
    final answer = Completer<List<FlightModel>>();
    flights.onSearch =
        (_) async => (flights: await answer.future, isPartial: false);
    await tester.pumpWidget(page());
    await tester.pump();

    expect(
        find.byKey(const ValueKey('flight-loading-skeletons')), findsOneWidget);
    answer.complete(const []);
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('flight-loading-skeletons')), findsNothing);
  });

  testWidgets('a failed search can be repeated or changed', (tester) async {
    usePhoneViewport(tester, height: 900);
    flights.onSearch = (_) async => throw StateError('offline');
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Live flight search is temporarily unavailable. Please try again.'),
        findsOneWidget);

    await tester.tap(find.text('Search Flights'));
    await tester.pumpAndSettle();
    expect(opened.single.name, AppRoutes.flightSearch);
    expect((opened.single.arguments! as FlightSearchRouteArgs).destinationCode,
        'CAI');
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    flights.onSearch = (_) async => (flights: [_flight()], isPartial: false);
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();
    expect(find.text('Scoutly Air'), findsOneWidget);
  });

  testWidgets('without flights the day can still be changed', (tester) async {
    usePhoneViewport(tester, width: 402, height: 874);
    flights.onSearch = (_) async => (flights: <FlightModel>[], isPartial: true);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(find.textContaining('No flights found from MJI to CAI'),
        findsOneWidget);
    expect(find.text('Search Flights'), findsOneWidget);

    await tester.tap(find.text('13'));
    await tester.pumpAndSettle();
    expect(flights.calls, contains('search MJI CAI 11/13'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sorts by duration', (tester) async {
    flights.onSearch = (_) async => (
          flights: [
            _flight(),
            _flight(
                id: 'flight-2', airline: 'Fast Air', price: 300, minutes: 60)
          ],
          isPartial: false
        );
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    double top(String airline) => tester.getTopLeft(find.text(airline)).dy;
    expect(top('Scoutly Air'), lessThan(top('Fast Air')));

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fastest'));
    await tester.pumpAndSettle();
    expect(top('Fast Air'), lessThan(top('Scoutly Air')));
  });

  testWidgets('fits a narrow phone in Arabic', (tester) async {
    usePhoneViewport(tester, width: 360, height: 800);
    await tester.pumpWidget(page(locale: const Locale('ar')));
    await tester.pumpAndSettle();

    expect(find.text('اختر الرحلة'), findsOneWidget);
    expect(find.textContaining('شركة طيران'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

FlightSearchParams _search() => FlightSearchParams(
      originCode: 'MJI',
      originCity: 'Tripoli',
      destinationCode: 'CAI',
      destinationCity: 'Cairo',
      departureDate: DateTime(2026, 11, 12),
    );

FlightModel _flight({
  String id = 'flight-1',
  String airline = 'Scoutly Air',
  double price = 120,
  int minutes = 135,
  int seats = 8,
}) =>
    FlightModel(
      id: id,
      airline: airline,
      airlineCode: 'ZA',
      flightNumber: 'ZA 204',
      originCode: 'MJI',
      originCity: 'Tripoli',
      destinationCode: 'CAI',
      destinationCity: 'Cairo',
      departureTime: DateTime(2026, 11, 12, 8, 15),
      arrivalTime: DateTime(2026, 11, 12, 10, 30),
      durationMinutes: minutes,
      isDirect: true,
      stops: 0,
      economyPrice: price,
      seatsAvailable: seats,
    );
