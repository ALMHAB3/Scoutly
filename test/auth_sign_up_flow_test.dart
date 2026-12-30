import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/auth/data/auth_repository.dart';
import 'package:scoutly/features/auth/view_models/confirm_email_view_model.dart';
import 'package:scoutly/features/auth/view_models/register_view_model.dart';
import 'package:scoutly/features/auth/views/confirm_email_screen.dart';
import 'package:scoutly/features/auth/views/register_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/sign_up_details.dart';
import 'package:scoutly/routes/app_routes.dart';

import 'auth/fakes.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ar'));

  testWidgets('an account is opened with the code that was mailed',
      (tester) async {
    final auth = await _openForm(tester);
    await _submit(tester, l10n);

    expect(auth.calls, ['sendSignUpCode ali@example.com ali_99']);
    expect(find.byType(ConfirmEmailScreen), findsOneWidget);
    expect(find.text('ali@example.com'), findsOneWidget);
    expect(find.text(l10n.confirmEmailSubtitle), findsOneWidget);

    // A wrong code is said next to the boxes, and the page stays.
    auth.fail('الرمز غير صحيح', AuthProblem.invalidCode);
    await tester.enterText(_code, '000000');
    await _settle(tester);
    expect(find.text('الرمز غير صحيح'), findsOneWidget);
    expect(find.byType(ConfirmEmailScreen), findsOneWidget);

    // The last digit sends it; Arabic digits count too.
    auth.succeed();
    await tester.enterText(_code, '٤٨٢913');
    await _settle(tester);
    expect(auth.calls.last,
        'register Ali ali@example.com +218912345678 long-enough ali_99 null 482913');
    expect(find.text('Splash destination'), findsOneWidget);
    expect(find.byType(RegisterScreen, skipOffstage: false), findsNothing);
  });

  testWidgets('a user name taken meanwhile leads back to its field',
      (tester) async {
    final auth = await _openForm(tester);
    await _submit(tester, l10n);
    auth.fail('taken', AuthProblem.usernameTaken);
    await tester.enterText(_code, '482913');
    await _settle(tester);

    expect(find.byType(ConfirmEmailScreen), findsNothing);
    expect(find.text(l10n.usernameTaken), findsOneWidget);
    expect(find.text('Ali'), findsOneWidget, reason: 'the form is kept');
  });

  testWidgets('the address can be corrected, a refusal keeps the form open',
      (tester) async {
    final auth = await _openForm(tester);
    await _submit(tester, l10n);
    await tester.tap(find.text(l10n.resetChangeEmail));
    await _settle(tester);
    expect(find.byType(ConfirmEmailScreen), findsNothing);

    auth.fail('هذا البريد مسجل');
    await tester.tap(find.text(l10n.createAccountButton));
    await _settle(tester);
    expect(find.text('هذا البريد مسجل'), findsOneWidget);
    expect(find.byType(ConfirmEmailScreen), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('leaving the form while the code is sent opens nothing',
      (tester) async {
    final auth = await _openForm(tester);
    auth.wait = Completer<void>();
    await _submit(tester, l10n);
    await tester.pumpWidget(const SizedBox.shrink());
    auth.wait!.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the page of the code needs the details of the account',
      (tester) async {
    _setViewport(tester);
    await tester.pumpWidget(_app(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                    AppRoutes.onGenerateRoute(
                        const RouteSettings(name: AppRoutes.confirmEmail))),
                child: const Text('open')))));
    await tester.pump();
    await tester.tap(find.text('open'));
    await _settle(tester);
    expect(find.byType(RegisterScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

final _code = find.descendant(
    of: find.byType(ConfirmEmailScreen), matching: find.byType(TextField));

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<FakeAuthRepository> _openForm(WidgetTester tester) async {
  _setViewport(tester);
  final auth = FakeAuthRepository();
  await tester.pumpWidget(_app(
    home: RegisterScreen(
        create: () => RegisterViewModel(auth: auth)..agreed = true),
    auth: auth,
  ));
  await tester.pump(const Duration(milliseconds: 100));
  return auth;
}

Future<void> _submit(WidgetTester tester, AppLocalizations l10n) async {
  final fields = find.byType(TextField);
  for (final (index, text) in const [
    'Ali',
    'Ali_99',
    'ali@example.com',
    '912345678',
    'long-enough',
    'long-enough',
  ].indexed) {
    await tester.ensureVisible(fields.at(index));
    await tester.enterText(fields.at(index), text);
  }
  await tester.ensureVisible(find.text(l10n.createAccountButton));
  await tester.pump();
  await tester.tap(find.text(l10n.createAccountButton));
  await _settle(tester);
}

Widget _app({required Widget home, FakeAuthRepository? auth}) => MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // Not `home`, which would also answer to the address of the splash screen.
      initialRoute: AppRoutes.register,
      onGenerateInitialRoutes: (_) =>
          [PageRouteBuilder<void>(pageBuilder: (_, __, ___) => home)],
      onGenerateRoute: (settings) => PageRouteBuilder<void>(
        settings: settings,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, __, ___) => settings.name == AppRoutes.confirmEmail
            ? ConfirmEmailScreen(
                details: settings.arguments! as SignUpDetails,
                create: (details) =>
                    ConfirmEmailViewModel(details, auth: auth!),
              )
            : const Scaffold(body: Text('Splash destination')),
      ),
    );

void _setViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}
