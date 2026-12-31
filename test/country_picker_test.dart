import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/constants/passport_countries.dart';
import 'package:scoutly/global_widgets/country_picker.dart';

void main() {
  testWidgets('a country is found by what people type', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showCountryPicker(context,
              title: 'Nationality',
              searchHint: 'Nationality',
              noResultsLabel: 'None',
              countries: passportCountries),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // Libya comes first.
    expect(
        tester.getTopLeft(find.byKey(const ValueKey('country-LY'))).dy,
        lessThan(
            tester.getTopLeft(find.byKey(const ValueKey('country-IS'))).dy));

    for (final (typed, iso) in const [
      ('ليبيا', 'LY'),
      ('الاردن', 'JO'),
      ('الإمارات', 'AE'),
      ('الامارات', 'AE'),
      ('Egypt', 'EG'),
      ('السعوديه', 'SA'),
    ]) {
      await tester.enterText(
          find.byKey(const ValueKey('country-search')), typed);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('country-$iso')), findsOneWidget,
          reason: typed);
    }
  });
}
