import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Features that still wait to be moved to MVVM (docs/MVVM.md). Remove a name
/// when its feature is moved; never add one.
const _waiting = <String>{};

/// Drawings and their data: no screens and no state.
const _withoutScreens = {'aircraft'};

/// Data that other features show: no screen of their own.
const _dataOnly = {'payment', 'price_alerts'};

/// Where the server may be called: the repositories, and what they share.
final _callsServer =
    RegExp(r'^lib/(core/(api|booking|data)|features/[^/]+/data)/');

void main() {
  final all = Directory('lib/features')
      .listSync()
      .whereType<Directory>()
      .map((dir) => dir.uri.pathSegments.lastWhere((part) => part.isNotEmpty))
      .toSet();
  final moved = all.difference(_waiting).difference(_withoutScreens);

  test('the lists name features that exist', () {
    expect(all, containsAll({..._waiting, ..._withoutScreens, ..._dataOnly}));
    expect(moved, contains('requests'));
  });

  test('only repositories call the server', () {
    for (final file in _files('lib')) {
      if (_callsServer.hasMatch(file.path)) continue;
      final code = file.readAsStringSync();
      for (final forbidden in ['ApiClient', 'package:dio/']) {
        expect(code, isNot(contains(forbidden)), reason: file.path);
      }
    }
  });

  for (final feature in moved) {
    final needed =
        _dataOnly.contains(feature) ? {'data'} : {'view_models', 'views'};
    group(feature, () {
      test('has only the folders of MVVM', () {
        final root = 'lib/features/$feature/';
        final parts = {
          for (final file in _files(root))
            file.path.substring(root.length).split('/').first,
        };
        expect(parts.difference({'data', 'view_models', 'views'}), isEmpty);
        expect(parts, containsAll(needed));
      });

      test('views neither ask for the session nor open repositories', () {
        for (final file in _files('lib/features/$feature/views')) {
          final code = file.readAsStringSync();
          expect(code, isNot(contains('Session.instance')), reason: file.path);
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
            'Session.instance',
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

Iterable<File> _files(String path) => [
      if (Directory(path).existsSync())
        ...Directory(path).listSync(recursive: true),
    ].whereType<File>().where((file) => file.path.endsWith('.dart'));
