import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/features/splash/presentation/screen/splash_screen.dart';
import 'package:scoutly/global_widgets/app_logo.dart';
import 'package:scoutly/l10n/app_localizations.dart';

void main() {
  testWidgets('the logo is the app icon picture', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AppLogo(size: 64)));
    final image = tester.widget<Image>(find.byType(Image));
    await tester.runAsync(
        () => precacheImage(image.image, tester.element(find.byType(Image))));
    expect(tester.takeException(), isNull);
  });

  testWidgets('logo paints at the size it is given', (tester) async {
    await tester.pumpWidget(const Center(child: AppLogo(size: 44)));
    expect(tester.getSize(find.byType(AppLogo)), const Size.square(44));
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(320, 568), Size(844, 390)]) {
    testWidgets('splash shows the logo above the name at $size',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SplashScreen(),
        onGenerateRoute: (_) =>
            MaterialPageRoute<void>(builder: (_) => const SizedBox()),
      ));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));

      final logo = tester.getRect(find.byType(AppLogo));
      expect(logo.top, greaterThanOrEqualTo(0));
      expect(logo.bottom, lessThan(tester.getRect(find.text('Scoutly')).top));
      expect(tester.takeException(), isNull);

      // Let the intro finish so no timers are left running.
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
