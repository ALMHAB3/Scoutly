import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/home/presentation/widgets/scoutly_fact_buddy.dart';
import 'package:scoutly/features/home/presentation/widgets/scoutly_facts.dart';
import 'package:scoutly/l10n/app_localizations.dart';

Widget _host({Key? buddyKey}) => MaterialApp(
      locale: const Locale('en'),
      home: Scaffold(
        body: SizedBox.expand(
          child: Stack(
            children: [
              Positioned.fill(child: ScoutlyFactBuddy(key: buddyKey)),
            ],
          ),
        ),
      ),
    );

void main() {
  testWidgets(
      'closing hides bot and bubble into a right-edge arrow that reopens with a new fact',
      (tester) async {
    await tester.pumpWidget(_host());
    expect(find.text('Did you know · Leptis Magna'), findsOneWidget);
    expect(find.bySemanticsLabel('Scoutly assistant'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);

    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Did you know'), findsNothing);
    expect(find.bySemanticsLabel('Scoutly assistant'), findsNothing);
    expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Show Scoutly assistant'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Scoutly assistant'), findsOneWidget);
    expect(find.text('Did you know · Cyrene'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);

    // Reopened on purpose: stays open until closed again.
    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Did you know · Cyrene'), findsOneWidget);
  });

  testWidgets('auto-hide collapses to the arrow tab and fresh mount shows bot again',
      (tester) async {
    await tester.pumpWidget(_host(buddyKey: const ValueKey('session-1')));
    expect(find.text('Did you know · Leptis Magna'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.textContaining('Did you know'), findsNothing);
    expect(find.bySemanticsLabel('Scoutly assistant'), findsNothing);
    expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);

    // Reopening the app mounts the widget fresh and shows the bot again.
    await tester.pumpWidget(_host(buddyKey: const ValueKey('session-2')));
    expect(find.text('Did you know · Leptis Magna'), findsOneWidget);
    expect(find.bySemanticsLabel('Scoutly assistant'), findsOneWidget);
  });

  testWidgets('X tucks the bot behind an edge arrow that brings a new fact',
      (tester) async {
    await tester.pumpWidget(_host());
    expect(find.text('Did you know · Leptis Magna'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Did you know'), findsNothing);
    expect(find.bySemanticsLabel('Scoutly assistant'), findsNothing);
    final arrow = find.bySemanticsLabel('Show Scoutly assistant');
    expect(arrow, findsOneWidget);

    await tester.tap(arrow);
    await tester.pumpAndSettle();
    expect(find.text('Did you know · Cyrene'), findsOneWidget);
    expect(find.bySemanticsLabel('Scoutly assistant'), findsOneWidget);
    expect(find.bySemanticsLabel('Show Scoutly assistant'), findsNothing);

    // Every reopen moves on to another fact.
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Show Scoutly assistant'));
    await tester.pumpAndSettle();
    expect(find.text('Did you know · Tripoli'), findsOneWidget);
  });

  testWidgets('the arrow points into the screen in Arabic as well',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SizedBox.expand(
          child: Stack(children: [Positioned.fill(child: ScoutlyFactBuddy())]),
        ),
      ),
    ));
    await tester.tap(find.bySemanticsLabel('إغلاق'));
    await tester.pumpAndSettle();
    final icon = tester.widget<Icon>(find.byIcon(Icons.chevron_left_rounded));
    expect(icon.icon, Icons.chevron_left_rounded);
    expect(
        Directionality.of(
            tester.element(find.byIcon(Icons.chevron_left_rounded))),
        TextDirection.ltr);
    expect(find.text('هل تعلم · ليبتس ماغنا'), findsNothing);
  });

  test('the bot has 57 facts, the same in Arabic and English', () {
    expect(scoutlyFactsAr.length, 57);
    expect(scoutlyFactsEn.length, scoutlyFactsAr.length);
    final arabic = RegExp(r'[\u0600-\u06FF]');
    for (var i = 0; i < scoutlyFactsAr.length; i++) {
      final ar = scoutlyFactsAr[i];
      final en = scoutlyFactsEn[i];
      expect(arabic.hasMatch(ar.place) && arabic.hasMatch(ar.text), isTrue,
          reason: 'Arabic fact $i');
      expect(arabic.hasMatch(en.place) || arabic.hasMatch(en.text), isFalse,
          reason: 'English fact $i');
      expect(ar.text.length, lessThan(150), reason: 'Arabic fact $i');
      expect(en.text.length, lessThan(150), reason: 'English fact $i');
    }
    final pairs = {for (final f in scoutlyFactsEn) '${f.place}|${f.text}'};
    expect(pairs.length, scoutlyFactsEn.length, reason: 'no repeated fact');
  });

  testWidgets('the bot keeps blinking and stops cleanly when removed',
      (tester) async {
    await tester.pumpWidget(_host());
    // Several blink cycles go by without errors.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
