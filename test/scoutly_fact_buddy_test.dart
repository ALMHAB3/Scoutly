import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/home/presentation/widgets/scoutly_fact_buddy.dart';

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
    await tester.pump();
    expect(find.textContaining('Did you know'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Scoutly assistant'));
    await tester.pump();
    expect(find.textContaining('Did you know'), findsOneWidget);

    // Reopened on purpose: it stays until closed.
    await tester.pump(const Duration(seconds: 20));
    expect(find.textContaining('Did you know'), findsOneWidget);
  });
}
