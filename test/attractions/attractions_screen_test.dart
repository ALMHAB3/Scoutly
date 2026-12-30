import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/attractions/view_models/attractions_view_model.dart';
import 'package:scoutly/features/attractions/views/attractions_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';

import 'fakes.dart';

void main() {
  late FakeAttractionsRepository places;

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home:
          AttractionsScreen(create: () => AttractionsViewModel(places: places)),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() => places = FakeAttractionsRepository());

  testWidgets('Arabic landmark search hides country and searches while typing',
      (tester) async {
    places.onSuggest = (_) async =>
        [suggestion('سرت القديمة', city: 'Sirt', type: 'landmark')];
    await open(tester);

    final field = find.byType(TextField).first;
    expect(tester.widget<TextField>(field).decoration!.hintText,
        'ابحث عن مدينة أو معلم');

    await tester.enterText(field, 'سرت');
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    expect(places.requests.single.search.city, 'Sirt');
    expect(places.requests.single.search.query, 'سرت القديمة');
    expect(places.requests.single.search.language, 'ar');
  });

  testWidgets('a suggested city is written in the field and can be cleared',
      (tester) async {
    await open(tester);

    await tester.tap(find.text('صبراتة'));
    await tester.pumpAndSettle();
    expect(places.requests.single.search.display, 'صبراتة');
    expect(find.widgetWithText(TextField, 'صبراتة'), findsOneWidget);

    await tester.tap(find.byTooltip('مسح البحث'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'صبراتة'), findsNothing);
    expect(places.calls, ['cancel']);
  });
}
