import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/attractions/presentation/screens/attraction_detail_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> open(WidgetTester tester, String? credit) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final place = AttractionModel.fromJson({
      'id': 'guide-ghirza',
      'name': 'Ghirza',
      'name_ar': 'قرزة',
      'city': 'Bani Walid',
      'country': 'Libya',
      'category': 'historical',
      'description': 'Romano-Libyan settlement',
      'description_ar': 'مستوطنة ليبية رومانية',
      'source_provider': 'scoutly_landmarks',
      'image_credit': credit,
      'image_source_url': 'https://commons.wikimedia.org/wiki/File:G.jpg',
      'image_license_url': 'https://creativecommons.org/licenses/by-sa/2.0/',
    });
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateRoute: (_) => MaterialPageRoute(
        settings: RouteSettings(arguments: place),
        builder: (_) => const AttractionDetailScreen(),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('a licensed photo shows its photographer, license and links',
      (tester) async {
    await open(tester, 'Jona Lendering · CC BY-SA 2.0');

    expect(find.text('مستوطنة ليبية رومانية'), findsOneWidget);
    expect(find.text('الصورة: Jona Lendering · CC BY-SA 2.0'), findsOneWidget);
    expect(find.text('صفحة الصورة'), findsOneWidget);
    expect(find.text('الترخيص'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a photo without a stored credit shows no credit row',
      (tester) async {
    await open(tester, null);

    expect(find.text('صفحة الصورة'), findsNothing);
  });
}
