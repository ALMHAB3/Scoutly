import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/transfers/view_models/taxi_rides_view_model.dart';
import 'package:scoutly/features/transfers/view_models/taxi_route_view_model.dart';
import 'package:scoutly/features/transfers/views/transfers_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';

import 'fakes.dart';

void main() {
  late FakeTransfersRepository transfers;
  setUp(() => transfers = FakeTransfersRepository());

  Future<void> show(WidgetTester tester,
      {String? from = 'Misrata', String? to = 'Tripoli'}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: TransfersScreen(
        initialFromLocation: from,
        initialToLocation: to,
        createRoute: ({from, to}) =>
            TaxiRouteViewModel(from: from, to: to, transfers: transfers),
        createRides: () => TaxiRidesViewModel(transfers: transfers),
        showMapTiles: false,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    // The road is asked for once the stops are on the map.
    await tester.pump(Duration.zero);
  }

  Future<void> wait(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds * 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder key(String name) => find.byKey(ValueKey(name));
  String field(WidgetTester tester, String name) => tester
      .widget<TextField>(
          find.descendant(of: key(name), matching: find.byType(TextField)))
      .controller!
      .text;

  testWidgets('route step places known cities and shows distance and time',
      (tester) async {
    await show(tester);

    expect(find.text('Route'), findsOneWidget);
    expect(find.text('Misrata'), findsOneWidget);
    expect(find.text('Tripoli'), findsOneWidget);
    // Misrata → Tripoli airports are ~180 km apart in a straight line.
    expect(find.textContaining(RegExp(r'^1[78]\d\.\d km$')), findsOneWidget);
    expect(find.text('~2h 55m drive'), findsOneWidget);
    expect(key('taxi-choose-car'), findsOneWidget);
    expect(transfers.calls, isEmpty);
  });

  testWidgets('swapping moves the cities between pickup and destination',
      (tester) async {
    await show(tester);
    await tester.tap(find.byIcon(Icons.swap_vert_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    expect(field(tester, 'taxi-pickup'), 'Tripoli');
    expect(field(tester, 'taxi-destination'), 'Misrata');
    await wait(tester);
  });

  testWidgets('without a pickup it starts where the customer is',
      (tester) async {
    await show(tester, from: null);
    expect(field(tester, 'taxi-pickup'), 'Tripoli street');
  });

  testWidgets('says why the customer cannot be found, and what is missing',
      (tester) async {
    transfers
      ..here = null
      ..locationError = CurrentLocationError.serviceDisabled;
    await show(tester, from: null);
    final l10n = AppLocalizations.of(tester.element(key('taxi-pickup')));
    expect(find.text(l10n.taxiLocationServiceDisabled), findsOneWidget);

    await wait(tester, 7);
    await tester.tap(key('taxi-choose-car'));
    await wait(tester);
    expect(find.text(l10n.transferLocationRequired), findsOneWidget);
    expect(transfers.calls, ['position']);
    await wait(tester, 7);
  });

  testWidgets('offers the rides for the route, and goes back to it',
      (tester) async {
    transfers.free = ApiResult.success(false);
    await show(tester);
    final l10n = AppLocalizations.of(tester.element(key('taxi-pickup')));
    await tester.tap(key('taxi-choose-car'));
    await wait(tester, 2);
    expect(find.text('Toyota Camry'), findsOneWidget);

    await tester.tap(key('taxi-book-7'));
    await wait(tester);
    expect(find.text(l10n.transferScheduleConflict), findsOneWidget);

    await tester.binding.handlePopRoute();
    await wait(tester);
    expect(find.text('Toyota Camry'), findsNothing);
    expect(key('taxi-choose-car'), findsOneWidget);
    await wait(tester, 7);
  });
}
