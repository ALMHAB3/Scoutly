import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/profile/view_models/passport_details_view_model.dart';
import 'package:scoutly/features/profile/views/widgets/passport_details_section.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/passport_profile.dart';

import 'fakes.dart';

void main() {
  for (final (language, title) in const [
    ('ar', 'بيانات جواز السفر'),
    ('en', 'Passport details'),
  ]) {
    testWidgets('passport form in $language names no encryption methods',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final profile = FakeProfileRepository()
        ..passportAnswer = const PassportProfile.empty();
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
      expect(find.textContaining(RegExp('RSA|AES')), findsNothing);
    });
  }
}
