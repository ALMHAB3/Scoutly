import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/profile/view_models/passport_details_view_model.dart';
import 'package:scoutly/features/profile/views/widgets/passport_details_section.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/passport_profile.dart';

import 'fakes.dart';

void main() {
  for (final (language, title, gender, choices) in const [
    ('ar', 'بيانات جواز السفر', 'الجنس كما في جواز السفر', ['ذكر', 'أنثى']),
    ('en', 'Passport details', 'Sex on passport', ['Male', 'Female']),
  ]) {
    testWidgets('passport form in $language offers a man and a woman',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final profile = FakeProfileRepository()
        ..passportAnswer = PassportProfile.fromJson(
            const {'gender': 'X', 'passport_number': 'YA123456'});
      await tester.pumpWidget(MaterialApp(
        locale: Locale(language),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: SingleChildScrollView(
            child: PassportDetailsSection(
              create: () => PassportDetailsViewModel(profile: profile),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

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
