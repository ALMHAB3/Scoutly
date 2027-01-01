import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_results_view_model.dart';
import 'package:scoutly/features/hotel_booking/view_models/hotel_search_view_model.dart';
import 'package:scoutly/features/hotel_booking/views/hotel_search_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/hotel_destination_suggestion.dart';
import 'package:scoutly/routes/app_routes.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeHotelsRepository hotels;
  setUp(() => hotels = FakeHotelsRepository()
    ..onDestinations =
        (_) async => [destination('Dubai', localizedName: 'دبي')]);

  Widget app(String language) => MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HotelSearchScreen(
          create: ({city}) => HotelSearchViewModel(
            city: city,
            hotels: hotels,
            results:
                HotelResultsViewModel(hotels: hotels, comparison: comparison()),
          ),
        ),
        routes: {
          AppRoutes.hotelResults: (_) =>
              const Scaffold(body: Text('Hotel results')),
        },
      );

  testWidgets('searches where the customer is only when asked to',
      (tester) async {
    await tester.pumpWidget(app('en'));
    await tester.pump(const Duration(milliseconds: 100));
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
    expect(hotels.calls, isEmpty);

    await tester.tap(find.byTooltip('Use my current location'));
    await tester.pumpAndSettle();
    expect(field.controller!.text, 'Misrata');
    expect(hotels.calls, ['place', 'near 32.325 15.061']);
    expect(find.text('Hotel results'), findsOneWidget);
  });

  test('uses English and Arabic plural forms for stay counts', () async {
    final english = await AppLocalizations.delegate.load(const Locale('en'));
    final arabic = await AppLocalizations.delegate.load(const Locale('ar'));

    expect(english.hotelNightsSummary(1), '1 night');
    expect(english.hotelRoomsSummary(2), '2 rooms');
    expect(english.hotelGuestsSummary(1), '1 guest');
    expect(arabic.hotelNightsSummary(2), 'ليلتان');
    expect(arabic.hotelNightsSummary(3), '3 ليالٍ');
    expect(arabic.hotelNightsSummary(11), '11 ليلة');
    expect(arabic.hotelRoomsSummary(2), 'غرفتان');
    expect(arabic.hotelRoomsSummary(11), '11 غرفة');
    expect(arabic.hotelGuestsSummary(2), 'ضيفان');
    expect(arabic.hotelGuestsSummary(11), '11 ضيف');
  });

  testWidgets('shows cities from the first letter, before the server answers',
      (tester) async {
    final answer = Completer<List<HotelDestinationSuggestion>>();
    hotels.onDestinations = (_) => answer.future;
    await tester.pumpWidget(app('ar'));
    final field = find.byType(TextField).first;

    await tester.enterText(field, 'ط');
    await tester.pump();
    expect(find.text('طرابلس'), findsOneWidget);
    expect(find.text('طبرق'), findsOneWidget);
    expect(find.text('ليبيا'), findsNWidgets(2));

    await tester.enterText(field, 'طر');
    await tester.pump();
    expect(find.text('طرابلس'), findsOneWidget);
    expect(find.text('طبرق'), findsNothing);
    await tester.tap(find.text('طرابلس'));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<TextField>(field).controller!.text, 'طرابلس');

    // Nothing is said about a single letter that no city starts with.
    await tester.enterText(field, 'ظ');
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('selects an English destination suggestion', (tester) async {
    await tester.pumpWidget(app('en'));

    final destinationField = find.byType(TextField).first;
    await tester.enterText(destinationField, 'du');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Dubai'), findsOneWidget);

    await tester.tap(find.text('Dubai'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(destinationField).controller!.text, 'Dubai');
  });

  testWidgets('renders Arabic destination names in an RTL locale',
      (tester) async {
    await tester.pumpWidget(app('ar'));

    final destinationField = find.byType(TextField).first;
    await tester.enterText(destinationField, 'دب');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('دبي'), findsOneWidget);

    await tester.tap(find.text('دبي'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(destinationField).controller!.text, 'دبي');
  });
}
