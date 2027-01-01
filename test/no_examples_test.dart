import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A label names what belongs into the field; it gives no example.
void main() {
  final word = RegExp(
      r'مثال(?!ي)|أمثلة|مثلا|مثلًا|، مثل |\bexample\b|\be\.g\b|\bsuch as\b',
      caseSensitive: false);

  test('no text of the app gives an example', () {
    final found = <String>[
      for (final language in const ['ar', 'en'])
        for (final MapEntry(:key, :value) in (jsonDecode(
                    File('lib/l10n/app_$language.arb').readAsStringSync())
                as Map<String, dynamic>)
            .entries)
          if (value is String && word.hasMatch(value)) '$language $key',
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.contains('l10n/'))
          for (final line in file.readAsLinesSync())
            if (!line.trimLeft().startsWith('//') &&
                word.hasMatch(line) &&
                line.contains(RegExp('[\'"]')))
              '${file.path}: ${line.trim()}',
    ];
    expect(found, isEmpty);
  });
}
