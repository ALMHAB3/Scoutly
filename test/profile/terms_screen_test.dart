import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/profile/views/terms_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';

void main() {
  for (final language in const ['ar', 'en']) {
    for (final showPrivacy in const [false, true]) {
      testWidgets(
          '${showPrivacy ? 'privacy policy' : 'terms'} in $language: customers '
          'write to our own domain', (tester) async {
        // Tall enough for the whole text.
        await tester.binding.setSurfaceSize(const Size(400, 4000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(MaterialApp(
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: TermsScreen(showPrivacy: showPrivacy),
        ));
        await tester.pumpAndSettle();

        final addresses = [
          for (final text in tester.widgetList<Text>(find.byType(Text)))
            ...RegExp(r'\w+@\w+\.\w+')
                .allMatches(text.data ?? '')
                .map((match) => match[0]),
        ];
        expect(addresses, ['support@scoutly.ly']);
      });
    }
  }
}
