import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/constants/app_theme.dart';
import 'package:scoutly/features/profile/presentation/screens/profile_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';

void main() {
  testWidgets('personal data uses the same menu-row style as trips and chats',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      theme: AppTheme.lightTheme(isArabic: true),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const ProfileScreen(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('الحساب'), findsOneWidget);
    expect(find.text('البيانات الشخصية'), findsOneWidget);
    expect(find.text('رحلاتي'), findsOneWidget);
    expect(find.text('سجل المحادثات'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
