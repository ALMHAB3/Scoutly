import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/global_widgets/ui/ui.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/l10n/app_localizations_en.dart';

import 'pull.dart';

void main() {
  final en = AppLocalizationsEn();
  late int refreshes;
  late Future<bool> answer;
  setUp(() {
    refreshes = 0;
    answer = Future.value(true);
  });

  Future<void> open(WidgetTester tester, Widget child) =>
      tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ScoutlyRefreshIndicator(
            onRefresh: () {
              refreshes++;
              return answer;
            },
            child: child,
          ),
        ),
      ));

  testWidgets('a pull reads the page again', (tester) async {
    await open(tester, ListView(children: const [Text('short')]));
    await pullDown(tester);
    expect(refreshes, 1);
    expect(find.text(en.refreshFailed), findsNothing);
  });

  testWidgets('a pull without an answer says so and keeps the page',
      (tester) async {
    answer = Future.value(false);
    await open(tester, ListView(children: const [Text('short')]));
    await pullDown(tester);
    expect(refreshes, 1);
    expect(find.text(en.refreshFailed), findsOneWidget);
    expect(find.text('short'), findsOneWidget);
  });

  testWidgets('an answer after the page closed is ignored', (tester) async {
    final late = Completer<bool>();
    answer = late.future;
    await open(tester, ListView(children: const [Text('short')]));
    await pullDown(tester);
    await tester.pumpWidget(const SizedBox());
    late.complete(false);
    await tester.pump(const Duration(seconds: 1));
    expect(refreshes, 1);
    expect(tester.takeException(), isNull);
  });

  group('a state that fills the page', () {
    const empty = PullableState(
        child: AppEmptyState(icon: Icons.search, title: 'Nothing here'));

    testWidgets('stays in the middle', (tester) async {
      await open(tester, empty);
      expect(tester.getCenter(find.byType(AppEmptyState)).dy,
          closeTo(tester.getCenter(find.byType(Scaffold)).dy, 1));
    });

    for (final (name, from) in [
      ('its text', null),
      ('the free space above it', const Offset(20, 20)),
    ]) {
      testWidgets('is pulled from $name', (tester) async {
        await open(tester, empty);
        await pullDown(tester, from: from);
        expect(refreshes, 1);
      });
    }

    testWidgets('scrolls when it is taller than the page', (tester) async {
      await open(
          tester,
          PullableState(
              child: AppEmptyState(
                  icon: Icons.search,
                  title: 'Nothing here',
                  body: 'a\n' * 60)));
      expect(tester.takeException(), isNull);
      final title = find.text('Nothing here');
      final before = tester.getTopLeft(title).dy;
      await tester.dragFrom(const Offset(400, 500), const Offset(0, -300));
      await tester.pump();
      expect(tester.getTopLeft(title).dy, lessThan(before - 200));
      expect(refreshes, 0);
    });
  });
}
