import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens [field] and chooses the country that [search] finds.
Future<void> chooseNationality(WidgetTester tester, Finder field,
    {String search = 'ليبيا', String iso = 'LY'}) async {
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('country-search')), search);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('country-$iso')));
  await tester.pumpAndSettle();
}
