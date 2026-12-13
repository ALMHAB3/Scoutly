import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/home/presentation/widgets/scoutly_fact_buddy.dart';
import 'package:scoutly/l10n/app_localizations.dart';

Widget _host() => const MaterialApp(
      locale: Locale('en'),
      home: Scaffold(
        body: SizedBox.expand(
          child: Stack(children: [Positioned.fill(child: ScoutlyFactBuddy())]),
        ),
      ),
    );

void main() {
  testWidgets('the fact bubble folds away on its own and the bot reopens it',
      (tester) async {
    await tester.pumpWidget(_host());
    expect(find.text('Did you know · Leptis Magna'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.textContaining('Did you know'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Scoutly assistant'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Did you know'), findsOneWidget);

    // Reopened on purpose: it stays until closed.
    await tester.pump(const Duration(seconds: 20));
    expect(find.textContaining('Did you know'), findsOneWidget);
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
}
