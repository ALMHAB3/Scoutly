import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/features/auth/presentation/screens/login_screen.dart';

void main() {
  for (final size in const [
    Size(360, 640),
    Size(402, 874),
    Size(1280, 900),
  ]) {
    testWidgets('login scene and sheet align on ${size.height}px screen',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 12);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewPadding);

      await tester.pumpWidget(const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: LoginScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      final sheetRect = tester.getRect(find.byType(SingleChildScrollView));
      expect(sheetRect.top, lessThan(size.height * 0.40));
      expect(find.byType(Image), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
