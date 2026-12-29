import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_results_view_model.dart';
import 'package:scoutly/features/hotel_booking/views/hotel_results_screen.dart';
import 'package:scoutly/global_widgets/price_comparison_controls.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/hotel_search.dart';
import 'package:scoutly/routes/app_routes.dart';

import 'fakes.dart';

void main() {
  late FakeHotelsRepository hotels;
  setUp(() => hotels = FakeHotelsRepository());

  Object? opened;

  Future<AppLocalizations> show(
      WidgetTester tester, HotelResultsViewModel results, Locale locale) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(results.dispose);
    await tester.pumpWidget(MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateRoute: (settings) {
        if (settings.name == AppRoutes.hotelDetail) {
          opened = settings.arguments;
          return MaterialPageRoute<void>(builder: (_) => const Scaffold());
        }
        return MaterialPageRoute<void>(
          settings: RouteSettings(arguments: results),
          builder: (_) => const HotelResultsScreen(),
        );
      },
    ));
    await tester.pump();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(HotelResultsScreen)));
    await tester.pump(const Duration(seconds: 1));
    return l10n;
  }

  for (final locale in const [Locale('en'), Locale('ar')]) {
    group(locale.languageCode, () {
      testWidgets('results stay usable without exchange rates', (tester) async {
        hotels.onSearch = (_) async => FakeHotelsRepository.answer([
              hotel('1', {
                'name': 'Example Hotel',
                'price_currency': 'EUR',
                'price_per_night': 50,
                'location_name':
                    'A very long street address in Benghazi, Libya',
              }),
            ]);
        final results = HotelResultsViewModel(
          hotels: hotels,
          comparison: comparison(load: () async => throw StateError('offline')),
        );
        await results.search(stay());
        results.setFilter(HotelFilter.budget);
        await show(tester, results, locale);

        // The fallback rate keeps the hotel filterable.
        expect(find.text('Example Hotel'), findsOneWidget);
        // Prices follow the profile currency: no "Compare in" control.
        expect(find.byType(PriceComparisonControls), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Example Hotel'));
        await tester.pumpAndSettle();
        expect((opened as HotelChoice).hotel.id, '1');
      });

      testWidgets('an empty search can be repeated', (tester) async {
        hotels.onSearch = (_) async => FakeHotelsRepository.answer(const []);
        final results =
            HotelResultsViewModel(hotels: hotels, comparison: comparison());
        await results.search(stay());
        final l10n = await show(tester, results, locale);
        expect(find.text(l10n.hotelNoResults), findsOneWidget);

        await tester.tap(find.text(l10n.tryAgain));
        await tester.pump();
        expect(hotels.calls, hasLength(2));
        expect(tester.takeException(), isNull);
      });

      testWidgets('says when the providers do not answer', (tester) async {
        hotels.onSearch = (_) async => throw StateError('unavailable');
        final results =
            HotelResultsViewModel(hotels: hotels, comparison: comparison());
        await results.search(stay());
        final l10n = await show(tester, results, locale);
        expect(find.text(l10n.hotelSearchUnavailable), findsOneWidget);
        expect(find.text(l10n.genericError), findsOneWidget);
        expect(find.text(l10n.tryAgain), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 8));
        await tester.pump(const Duration(seconds: 1));
      });
    });
  }

  testWidgets('without results it waits', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: HotelResultsScreen(),
    ));
    await tester.pump();
    expect(find.byType(HotelResultsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
