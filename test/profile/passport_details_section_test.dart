import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/profile/view_models/passport_details_view_model.dart';
import 'package:scoutly/features/profile/views/widgets/passport_details_section.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/passport_profile.dart';

import '../nationality.dart';
import 'fakes.dart';

void main() {
  Future<void> open(WidgetTester tester, String language,
      FakeProfileRepository profile) async {
    await tester.binding.setSurfaceSize(const Size(400, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SingleChildScrollView(
          child: PassportDetailsSection(
            create: () => PassportDetailsViewModel(profile: profile),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the nationality is chosen from the countries', (tester) async {
    final profile = FakeProfileRepository()
      ..passportAnswer = const PassportProfile(
        fullName: 'Ali Salem',
        dateOfBirth: '1990-04-12',
        gender: 'M',
        nationality: 'Libyan',
        passportNumber: 'YA123456',
        issuingCountry: 'LY',
        passportExpiry: '2031-01-01',
        hasImage: false,
      );
    await open(tester, 'ar', profile);
    // Typed in an earlier version.
    expect(find.text('Libyan'), findsOneWidget);

    await chooseNationality(tester, find.text('الجنسية'));
    // Written like what is typed in the other fields.
    expect(tester.widget<Text>(find.text('ليبيا (Libya)')).style,
        Theme.of(tester.element(find.text('الجنسية'))).textTheme.bodyLarge);
    await tester.tap(find.text('حفظ بيانات الجواز'));
    await tester.pumpAndSettle();
    expect(profile.savedPassport?.nationality, 'Libya');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the nationality gives the code of the country', (tester) async {
    final profile = FakeProfileRepository()
      ..passportAnswer = const PassportProfile(
        fullName: 'Ali Salem',
        dateOfBirth: '1990-04-12',
        gender: 'M',
        nationality: '',
        passportNumber: 'YA123456',
        issuingCountry: '',
        passportExpiry: '2031-01-01',
        hasImage: false,
      );
    await open(tester, 'ar', profile);
    await chooseNationality(tester, find.text('الجنسية'));
    expect(find.widgetWithText(TextField, 'LY'), findsOneWidget);
    await tester.tap(find.text('حفظ بيانات الجواز'));
    await tester.pumpAndSettle();
    expect(profile.savedPassport?.issuingCountry, 'LY');
    await tester.pump(const Duration(seconds: 5));
  });

  for (final (language, title, gender, choices) in const [
    ('ar', 'بيانات جواز السفر', 'الجنس كما في جواز السفر', ['ذكر', 'أنثى']),
    ('en', 'Passport details', 'Sex on passport', ['Male', 'Female']),
  ]) {
    testWidgets('passport form in $language offers a man and a woman',
        (tester) async {
      final profile = FakeProfileRepository()
        ..passportAnswer = PassportProfile.fromJson(
            const {'gender': 'X', 'passport_number': 'YA123456'});
      await open(tester, language, profile);

      expect(find.text(title), findsOneWidget);
      // The X of an earlier version has to be chosen again.
      await tester.tap(find.text(gender));
      await tester.pumpAndSettle();
      expect(
          tester
              .widgetList<DropdownMenuItem<String>>(
                  find.byType(DropdownMenuItem<String>))
              .map((item) => (item.child as Text).data)
              .toSet(),
          choices.toSet());
    });
  }
}
