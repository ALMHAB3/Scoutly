import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/auth/presentation/screens/register_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';

void main() {
  testWidgets('sign-up offers an optional user name and explains its rule',
      (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
        locale: Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RegisterScreen()));
    await tester.pump(const Duration(milliseconds: 100));

    final l10n = lookupAppLocalizations(const Locale('ar'));
    final field = find.byWidgetPredicate((widget) =>
        widget is TextField &&
        widget.decoration?.hintText == l10n.usernameOptionalHint);
    final submit = find.text(l10n.createAccountButton);

    Future<void> send(String name) async {
      await tester.ensureVisible(field);
      await tester.enterText(field, name);
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
      await tester.pump();
    }

    await send('1 bad');
    expect(find.text(l10n.usernameRules), findsOneWidget);
    await send('');
    expect(find.text(l10n.usernameRules), findsNothing);
    await send('Ali_99');
    expect(find.text(l10n.usernameRules), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
