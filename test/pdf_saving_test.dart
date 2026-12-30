import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/utils/pdf_saving.dart';

import 'downloads.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pdf = utf8.encode('%PDF-1.7 ticket');
  late FakePhone phone;

  setUp(() => phone = FakePhone());
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('an Android phone keeps the file in its Downloads folder', () async {
    expect(await savePdf(pdf, 'ticket.pdf'), isTrue);
    expect(phone.downloads, [(name: 'ticket.pdf', start: '%PDF-')]);
    expect(phone.shared, isEmpty);
  });

  test('where that is not possible the customer chooses the place', () async {
    phone.isOld = true;
    expect(await savePdf(pdf, 'ticket.pdf'), isFalse);
    phone
      ..isOld = false
      ..isBroken = true;
    expect(await savePdf(pdf, 'ticket.pdf'), isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    phone.isBroken = false;
    expect(await savePdf(pdf, 'ticket.pdf'), isFalse);

    expect(phone.downloads, isEmpty);
    expect(phone.shared, List.filled(3, (name: 'ticket.pdf', start: '%PDF-')));
  });
}
