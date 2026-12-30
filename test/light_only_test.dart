import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the app stays light on a phone in dark mode', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    // Chosen in a version that still had a dark mode.
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    FlutterSecureStorage.setMockInitialValues({});

    await tester.pumpWidget(const ScoutlyApp());

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.light);
    expect(app.darkTheme, isNull);
    expect(Theme.of(tester.element(find.byType(Navigator).first)).brightness,
        Brightness.light);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 12));
  });

  test('Android opens the app on a light window in dark mode too', () {
    expect(
        Directory('android/app/src/main/res')
            .listSync()
            .map((entry) => entry.path.split('/').last)
            .where((name) => name.contains('night')),
        isEmpty);
  });

  test('no screen has colours for a dark mode', () {
    final branches = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          if (RegExp(r'\b(ui)?isDark\b|brightness == Brightness\.dark',
                  caseSensitive: false)
              .hasMatch(file.readAsStringSync()))
            file.path,
    ];
    expect(branches, isEmpty);
  });
}
