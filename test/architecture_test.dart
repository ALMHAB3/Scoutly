import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Features that still wait to be moved to MVVM (docs/MVVM.md). Remove a name
/// when its feature is moved; never add one.
const _waiting = {
  'admin', 'attractions', 'auth', 'car_rental', 'chatbot', 'favorites', //
  'flight_booking', 'home', 'hotel_booking', 'nearby', 'notifications',
  'onboarding', 'price_alerts', 'profile', 'splash', 'transfers', 'trips',
  'visa',
};

/// Drawings and their data: no screens and no state.
const _withoutScreens = {'aircraft'};

void main() {
  final all = Directory('lib/features')
      .listSync()
      .whereType<Directory>()
      .map((dir) => dir.uri.pathSegments.lastWhere((part) => part.isNotEmpty))
      .toSet();
  final moved = all.difference(_waiting).difference(_withoutScreens);

  test('the lists name features that exist', () {
    expect(all, containsAll({..._waiting, ..._withoutScreens}));
    expect(moved, contains('requests'));
  });

  for (final feature in moved) {
    group(feature, () {
      test('has only the folders of MVVM', () {
        final parts = Directory('lib/features/$feature')
            .listSync()
            .map((e) => e.uri.pathSegments.lastWhere((p) => p.isNotEmpty))
            .toSet();
        expect(parts.difference({'data', 'view_models', 'views'}), isEmpty);
        expect(parts, containsAll({'view_models', 'views'}));
      });

      test('views neither call the server nor open repositories', () {
        for (final file in _files('lib/features/$feature/views')) {
          final code = file.readAsStringSync();
          expect(code, isNot(contains('ApiService')), reason: file.path);
          expect(code, isNot(matches(RegExp(r'''import '[^']*/data/'''))),
              reason: file.path);
        }
      });

      test('view models know neither widgets nor the server', () {
        for (final file in _files('lib/features/$feature/view_models')) {
          final code = file.readAsStringSync();
          for (final forbidden in [
            'package:flutter/material.dart',
            'package:flutter/widgets.dart',
            'package:flutter/cupertino.dart',
            'package:dio/',
            'BuildContext',
            'ApiService',
            'app_localizations.dart',
            '/views/',
          ]) {
            expect(code, isNot(contains(forbidden)), reason: file.path);
          }
        }
      });
    });
  }
}

Iterable<File> _files(String path) => Directory(path)
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'));
