import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/auth/views/login_screen.dart';
import 'package:scoutly/features/auth/views/register_screen.dart';
import 'package:scoutly/features/home/views/widgets/home_header.dart';
import 'package:scoutly/features/notifications/views/widgets/notification_bell.dart';
import 'package:scoutly/features/onboarding/views/onboarding_screen.dart';
import 'package:scoutly/global_widgets/language_button.dart';
import 'package:scoutly/global_widgets/locale_controller.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The language is changed with one tap where the customer is, before signing
/// in too.
void main() {
  final locale = LocaleController.instance;

  Future<void> show(WidgetTester tester, Widget page,
      {double width = 360}) async {
    SharedPreferences.setMockInitialValues({});
    await locale.setLocale(const Locale('ar'));
    tester.view.physicalSize = Size(width, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ListenableBuilder(
      listenable: locale,
      builder: (_, __) => MaterialApp(
        locale: locale.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: page,
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> change(WidgetTester tester, String to) async {
    await tester.tap(find.text(to));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the home page changes its language with one tap',
      (tester) async {
    await show(tester, const Scaffold(body: HomeHeader(topPad: 24)));
    expect(find.text('خطط لرحلتك القادمة'), findsOneWidget);

    await change(tester, 'EN');
    expect(find.text('Plan your next trip'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('locale'), 'en');

    await change(tester, 'ع');
    expect(find.text('خطط لرحلتك القادمة'), findsOneWidget);
  });

  for (final width in [320.0, 360.0]) {
    testWidgets('title, language and bell fit side by side on $width',
        (tester) async {
      await show(tester, const Scaffold(body: HomeHeader(topPad: 24)),
          width: width);
      for (final title in ['خطط لرحلتك القادمة', 'Plan your next trip']) {
        final button = tester.getRect(find.byType(LanguageButton));
        expect(tester.getRect(find.text(title)).right,
            lessThanOrEqualTo(button.left));
        expect(button.right,
            lessThan(tester.getRect(find.byType(NotificationBell)).left));
        expect(button.shortestSide, greaterThanOrEqualTo(48));
        if (title.startsWith('خ')) await change(tester, 'EN');
      }
    });
  }

  testWidgets('the sign-in page changes its language and keeps what was typed',
      (tester) async {
    await show(tester, const LoginScreen());
    await tester.enterText(find.byType(TextField).first, 'me@example.com');
    await change(tester, 'English');
    expect(find.text('Login'), findsWidgets);
    expect(find.text('me@example.com'), findsOneWidget);
    await change(tester, 'العربية');
    expect(find.text('تسجيل الدخول'), findsWidgets);
  });

  testWidgets('a screen reader changes the language too', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final page in const [
      LoginScreen(),
      OnboardingScreen(),
      Scaffold(body: HomeHeader(topPad: 24)),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await show(tester, page);
      final button = find.semantics.byLabel('English');
      expect(tester.getSize(find.byType(LanguageButton)),
          button.evaluate().single.rect.size);
      tester.semantics.tap(button);
      await tester.pump();
      expect(locale.locale.languageCode, 'en', reason: '$page');
      await tester.pump(const Duration(seconds: 1));
    }
    semantics.dispose();
  });

  testWidgets('the way back and the language are on opposite sides',
      (tester) async {
    await show(tester, const Scaffold());
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const RegisterScreen()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final back = find.byIcon(Icons.arrow_forward_ios_rounded);
    expect(tester.getCenter(back).dx, greaterThan(180));
    expect(tester.getRect(find.byType(LanguageButton)).right, lessThan(180));
  });

  testWidgets('the first pages offer the other language', (tester) async {
    await show(tester, const OnboardingScreen());
    await change(tester, 'English');
    expect(find.text('Skip'), findsOneWidget);
  });
}
