import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/core/utils/validators.dart';
import 'package:scoutly/features/profile/presentation/screens/profile_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final original = ApiService.instance.currentUser;
  tearDown(() => ApiService.instance.currentUser = original);

  Future<void> open(WidgetTester tester, String? username) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ApiService.instance.currentUser = UserModel(
      id: 7,
      name: 'علي سالم',
      email: 'ali@example.com',
      phone: '0912345678',
      username: username,
    );
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ProfileScreen(),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the profile shows the user name, not the email', (tester) async {
    await open(tester, 'ali_s');

    expect(find.text('علي سالم'), findsOneWidget);
    expect(find.text('@ali_s'), findsOneWidget);
    expect(find.text('ali@example.com'), findsNothing);
  });

  testWidgets('profile removes the summary box but keeps the detail links',
      (tester) async {
    await open(tester, 'ali_s');
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ProfileScreen)));

    expect(find.text(l10n.profileStatTrips), findsNothing);
    expect(find.text(l10n.profileStatChats), findsNothing);
    expect(find.text(l10n.profileStatSaved), findsNothing);
    expect(find.text(l10n.myTrips), findsOneWidget);
    expect(find.text(l10n.favorites), findsOneWidget);
    expect(find.text(l10n.chatHistory), findsOneWidget);
  });

  testWidgets('the personal data button opens the account details',
      (tester) async {
    await open(tester, null);
    expect(find.textContaining('@'), findsNothing);

    await tester.tap(find.text('البيانات الشخصية'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('اسم المستخدم'), findsOneWidget);
    expect(find.text('ali@example.com'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('user names follow the server rule and may be left empty', () {
    final check = Validators.usernameValidator('bad');
    for (final name in ['', 'ali_', 'Alis', 'Ali_99']) {
      expect(check(name), isNull, reason: name);
    }
    for (final name in [
      'ab',
      'ali',
      '9ali',
      'ali saif',
      'ali.s',
      'ali-s',
      'ali@s',
      'علي',
      'a' * 21
    ]) {
      expect(check(name), 'bad', reason: name);
    }
  });
}
