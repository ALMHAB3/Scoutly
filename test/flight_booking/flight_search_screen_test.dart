import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/view_models/airport_search_view_model.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_search_view_model.dart';
import 'package:scoutly/features/flight_booking/views/flight_search_screen.dart';
import 'package:scoutly/features/flight_booking/views/widgets/airport_search_sheet.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/flight_search.dart';
import 'package:scoutly/routes/app_routes.dart';

import 'details_page.dart';
import 'fakes.dart';

void main() {
  late FakeFlightsRepository flights;
  late List<RouteSettings> opened;

  setUp(() {
    flights = FakeFlightsRepository();
    opened = [];
  });

  Widget app(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        onGenerateRoute: (settings) {
          opened.add(settings);
          return MaterialPageRoute(builder: (_) => const Scaffold());
        },
        home: home,
      );

  Widget form({
    FlightSearchRouteArgs start = const FlightSearchRouteArgs(),
    Locale locale = const Locale('en'),
  }) =>
      app(
        FlightSearchScreen(
          start: start,
          create: (start) =>
              FlightSearchViewModel(start: start, flights: flights),
        ),
        locale: locale,
      );

  testWidgets('searches between the shown airports', (tester) async {
    usePhoneViewport(tester, width: 600, height: 1000);
    await tester.pumpWidget(form());
    await tester.pumpAndSettle();
    expect(find.textContaining('Misrata'), findsOneWidget);
    expect(find.textContaining('Tripoli'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.swap_vert_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Round Trip'));
    await tester.pumpAndSettle();
    expect(find.text('Return'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();

    expect(opened.single.name, AppRoutes.flightResults);
    final params = opened.single.arguments! as FlightSearchParams;
    expect(params.originCode, 'MJI');
    expect(params.destinationCity, 'Misrata');
    expect(params.isRoundTrip, isTrue);
  });

  testWidgets('the calendar opens whatever day it starts with', (tester) async {
    final today = DateUtils.dateOnly(DateTime.now());
    await tester.pumpWidget(form(
        start: FlightSearchRouteArgs(
            departureDate: DateTime(today.year, today.month, today.day - 2),
            returnDate: DateTime(today.year, today.month, today.day - 1),
            roundTrip: true)));
    await tester.pumpAndSettle();
    for (final field in ['Departure', 'Return']) {
      await tester.tap(find.text(field));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: field);
      expect(find.byType(DatePickerDialog), findsOneWidget, reason: field);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('needs two different airports', (tester) async {
    usePhoneViewport(tester, height: 1000);
    await tester.pumpWidget(form(
        start: const FlightSearchRouteArgs(
            originCode: 'MJI', destinationCode: 'MJI')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pump();

    expect(opened, isEmpty);
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)));
    expect(find.text(l10n.selectDifferentAirports), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('names the cities in Arabic', (tester) async {
    usePhoneViewport(tester, width: 600, height: 1000);
    await tester.pumpWidget(form(locale: const Locale('ar')));
    await tester.pumpAndSettle();
    expect(find.textContaining('مصراتة'), findsOneWidget);
    expect(find.textContaining('طرابلس'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('finds an airport by what is typed', (tester) async {
    AirportOption? chosen;
    await tester.pumpWidget(app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => chosen = await showModalBottomSheet(
            context: context,
            builder: (_) => AirportSearchSheet(
                create: () => AirportSearchViewModel(flights: flights)),
          ),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tun');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(flights.calls, contains('airports tun'));

    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(chosen?.code, 'TUN');
  });
}
