import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/auth/logic/auth_controller.dart';
import 'package:scoutly/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:scoutly/features/auth/presentation/screens/verify_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/routes/app_routes.dart';

void main() {
  test('demo reset mode is limited to Replit preview hosts', () {
    expect(
        ApiService.isDemoPasswordResetHost('project.spock.replit.dev'), isTrue);
    expect(ApiService.isDemoPasswordResetHost('localhost'), isTrue);
    expect(ApiService.isDemoPasswordResetHost('project.replit.app'), isFalse);
    expect(
        ApiService.isDemoPasswordResetHost('replit.dev.example.com'), isFalse);
  });

  testWidgets(
      'sending a reset code opens reset page and successful reset returns to login',
      (tester) async {
    _setViewport(tester);
    final auth = _FakeAuthController();
    addTearDown(auth.dispose);
    await tester.pumpWidget(_app(auth));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(
        find.byType(TextField).first, 'traveler@example.com');
    await tester.tap(find.text('Send Reset Code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(auth.sentEmail, 'traveler@example.com');
    expect(find.byType(VerifyScreen), findsOneWidget);
    expect(find.text('traveler@example.com'), findsOneWidget);

    expect(find.text('Step 2 of 3'), findsOneWidget);

    // The last digit submits the code; Arabic digits count too.
    await tester.enterText(find.byType(TextField).first, '١٢٣456');
    await _settle(tester);
    expect(find.text('Step 3 of 3'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'travel-pass-42');
    await tester.enterText(find.byType(TextField).at(1), 'travel-pass-42');
    await _submitPassword(tester);

    expect(auth.resetEmail, 'traveler@example.com');
    expect(auth.resetCode, '123456');
    expect(auth.resetPasswordValue, 'travel-pass-42');
    expect(
      find.text('Your password has been updated successfully.'),
      findsOneWidget,
    );

    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Login destination'), findsOneWidget);
    expect(find.byType(VerifyScreen), findsNothing);
  });

  testWidgets('each step says what is wrong next to its field', (tester) async {
    final auth = await _openCodeStep(tester);

    await tester.enterText(find.byType(TextField).first, '123');
    await tester.ensureVisible(find.text('Verify Code'));
    await tester.tap(find.text('Verify Code'));
    await _settle(tester);
    expect(find.text('Enter the 6-digit verification code'), findsOneWidget);

    auth
      ..verifySuccess = false
      ..errorMessage = 'The reset code is invalid or expired.';
    await tester.enterText(find.byType(TextField).first, '999999');
    await _settle(tester);
    expect(find.text('The reset code is invalid or expired.'), findsOneWidget);
    expect(find.text('Step 2 of 3'), findsOneWidget);

    auth.verifySuccess = true;
    await tester.enterText(find.byType(TextField).first, '123456');
    await _settle(tester);

    await tester.enterText(find.byType(TextField).at(0), 'short');
    await _submitPassword(tester);
    expect(find.text('Use at least 8 characters'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'travel-pass-42');
    await tester.enterText(find.byType(TextField).at(1), 'another-pass-42');
    await _submitPassword(tester);
    expect(find.text("Passwords don't match"), findsOneWidget);
    expect(auth.resetCode, isNull);

    // A code that expired meanwhile leads back to where one is requested.
    auth.resetSuccess = false;
    await tester.enterText(find.byType(TextField).at(1), 'travel-pass-42');
    await _submitPassword(tester);
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('The reset code is invalid or expired.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a new code can be requested after a minute', (tester) async {
    final auth = await _openCodeStep(tester);
    auth.sentEmail = null;
    expect(find.textContaining('Resend code'), findsNothing);

    for (var second = 0; second < 60; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    final resend = find.textContaining('Resend code', findRichText: true);
    await tester.ensureVisible(resend);
    await tester.tap(resend);
    await tester.pump();
    expect(auth.sentEmail, 'traveler@example.com');
    expect(find.textContaining('Resend in'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reset request failure stays on forgot-password screen',
      (tester) async {
    _setViewport(tester);
    final auth = _FakeAuthController()
      ..sendSuccess = false
      ..errorMessage = 'Password recovery email is not configured.';
    addTearDown(auth.dispose);
    await tester.pumpWidget(_app(auth));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(
        find.byType(TextField).first, 'traveler@example.com');
    await tester.tap(find.text('Send Reset Code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Forgot Your Password?'), findsOneWidget);
    expect(find.text('Verify Your'), findsNothing);
    expect(find.text('Password recovery email is not configured.'),
        findsOneWidget);
  });
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _submitPassword(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Reset Password'));
  await tester.tap(find.text('Reset Password'));
  await _settle(tester);
}

Future<_FakeAuthController> _openCodeStep(WidgetTester tester) async {
  _setViewport(tester);
  final auth = _FakeAuthController();
  addTearDown(auth.dispose);
  await tester.pumpWidget(_app(auth));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.enterText(find.byType(TextField).first, 'traveler@example.com');
  await tester.tap(find.text('Send Reset Code'));
  await _settle(tester);
  return auth;
}

Widget _app(_FakeAuthController auth) {
  return MaterialApp(
    home: ForgotPasswordScreen(authController: auth),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    onGenerateRoute: (settings) {
      switch (settings.name) {
        case AppRoutes.verifyCode:
          return PageRouteBuilder<void>(
            settings: settings,
            transitionDuration: Duration.zero,
            pageBuilder: (_, __, ___) => VerifyScreen(
              email: settings.arguments! as String,
              authController: auth,
            ),
          );
        case AppRoutes.auth:
          return PageRouteBuilder<void>(
            settings: settings,
            transitionDuration: Duration.zero,
            pageBuilder: (_, __, ___) => const Scaffold(
              body: Center(child: Text('Login destination')),
            ),
          );
      }
      return null;
    },
  );
}

void _setViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _FakeAuthController extends AuthController {
  bool sendSuccess = true;
  bool verifySuccess = true;
  bool resetSuccess = true;
  String? sentEmail;
  String? resetEmail;
  String? resetCode;
  String? resetPasswordValue;

  @override
  Future<bool> sendResetCode({required String email}) async {
    sentEmail = email;
    return sendSuccess;
  }

  @override
  Future<bool> verifyResetCode({
    required String email,
    required String code,
  }) async {
    return verifySuccess;
  }

  @override
  Future<bool> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    resetEmail = email;
    resetCode = code;
    if (resetSuccess) resetPasswordValue = newPassword;
    return resetSuccess;
  }
}
