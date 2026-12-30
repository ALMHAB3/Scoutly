import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Words that exist only in dialect; a formal text never needs one.
const _dialect = [
  'اللي', 'مفيش', 'مافيش', 'مش', 'عشان', 'علشان', 'عايز', 'عاوز', //
  'دلوقتي', 'ازاي', 'إزاي', 'ليه', 'فين', 'ايه', 'إيه', 'ده', 'دي', 'دول',
  'كده', 'بتاع', 'بتاعك', 'لسه', 'برضه', 'برضو', 'حاجة', 'زي', 'احنا', 'إحنا',
  'انت', 'جوه', 'شوية', 'يلا', 'تاني', 'النهارده', 'بكرة', 'امبارح', 'كود',
  'باسورد', 'إيميل', 'غلط',
];
const _letter = '[\u0621-\u064a\u064b-\u0652]';

void main() {
  test('what the app says in Arabic is formal, not dialect', () {
    // The words, and present or future verbs with the dialect's prefix.
    final dialect = RegExp('(?<!$_letter)و?(?:${_dialect.join('|')}|'
        'بن(?:عرض|قدم|حفظ|جهز)$_letter*|هي(?:شتغل|وصل|ظهر|تم)$_letter*)'
        '(?!$_letter)');
    final texts = jsonDecode(File('lib/l10n/app_ar.arb').readAsStringSync())
        as Map<String, dynamic>;
    expect({
      for (final entry in texts.entries)
        if (!entry.key.startsWith('@') && dialect.hasMatch('${entry.value}'))
          entry.key: entry.value,
    }, isEmpty);

    // Texts written inside the screens; comments are not shown to anyone.
    final quoted = RegExp('\'[^\']*\'|"[^"]*"');
    final found = [
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) =>
              file.path.endsWith('.dart') && !file.path.contains('l10n')))
        for (final line in file.readAsLinesSync())
          if (!line.trimLeft().startsWith('//'))
            for (final text in quoted.allMatches(line))
              if (dialect.hasMatch(text[0]!)) '${file.path}: ${text[0]}',
    ];
    expect(found, isEmpty);
  });
}
