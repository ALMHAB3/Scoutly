import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/features/attractions/logic/attractions_controller.dart';
import 'package:scoutly/features/attractions/presentation/screens/attractions_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:scoutly/models/attraction_place_suggestion.dart';
import 'package:scoutly/models/attraction_search_page.dart';
import 'package:scoutly/core/services/current_location_service.dart';

void main() {
  testWidgets('Arabic landmark search hides country and searches while typing',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    String? searchedCity;
    String? searchedPlaceId;
    final controller = AttractionsController(
      searchPage: ({
        required String city,
        String? category,
        String? country,
        String? language,
        double? latitude,
        double? longitude,
        double? south,
        double? west,
        double? north,
        double? east,
        String? placeId,
        String? query,
        int limit = 40,
        int offset = 0,
      }) async {
        searchedCity = city;
        searchedPlaceId = placeId;
        return const AttractionSearchPage(
          attractions: <AttractionModel>[],
          totalCount: 0,
          hasMore: false,
        );
      },
      searchSuggestions: (query, {language}) async => const [
        AttractionPlaceSuggestion(
          label: 'سرت القديمة',
          city: 'Sirt',
          country: 'Libya',
          countryCode: 'ly',
          resultType: 'landmark',
          placeId: 'sirt-old-town',
        ),
      ],
      loadCurrentPlace: () async => throw const CurrentLocationException(
        CurrentLocationError.permissionDenied,
      ),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AttractionsScreen(controller: controller),
    ));
    await tester.pumpAndSettle();

    final searchField = tester.widget<TextField>(find.byType(TextField).first);
    expect(searchField.decoration!.hintText, 'ابحث عن مدينة أو معلم');
    expect(searchField.decoration!.hintText, isNot(contains('دولة')));

    await tester.enterText(find.byType(TextField).first, 'سرت');
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    expect(searchedCity, 'Sirt');
    expect(searchedPlaceId, 'sirt-old-town');
    expect(controller.isLoading, isFalse);
  });
}
