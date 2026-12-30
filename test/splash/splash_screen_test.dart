import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/features/splash/views/splash_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';

void main() {
  for (final size in const [Size(390, 844), Size(320, 568), Size(844, 390)]) {
    testWidgets('splash shows the name, without the app icon, at $size',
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

      final name = tester.getRect(find.text('Scoutly'));
      expect(name.top, greaterThanOrEqualTo(size.height * 0.15));
      expect(name.bottom, lessThan(size.height / 2));
      // The only pictures are those of the herd.
      for (final image in tester.widgetList<Image>(find.byType(Image))) {
        expect((image.image as AssetImage).assetName, contains('camel'));
      }
      expect(tester.takeException(), isNull);

      // Let the intro finish so no timers are left running.
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
