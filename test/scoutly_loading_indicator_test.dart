import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/global_widgets/scoutly_loading_indicator.dart';
import 'package:scoutly/global_widgets/scoutly_refresh_indicator.dart';
import 'package:scoutly/global_widgets/walking_rider.dart';
import 'package:scoutly/l10n/app_localizations.dart';

void main() {
  testWidgets('camel loader animates inside a compact Arabic layout',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('ar'),
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: ScoutlyLoadingIndicator(),
            ),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(ScoutlyLoadingIndicator)),
        const Size(20, 20));
    expect(find.bySemanticsLabel('جارٍ التحميل'), findsOneWidget);

    final artwork = find.byKey(const ValueKey('camel-artwork'));
    final originalPosition = tester.getTopLeft(artwork);
    double strides() => tester.widget<WalkingRider>(artwork).stride.value;
    expect(strides(), 0);
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.getTopLeft(artwork), originalPosition);
    expect(strides(), greaterThan(0.1));

    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the rider sits right above the middle of the dots',
      (tester) async {
    for (final size in const [Size(72, 72), Size(20, 20), Size(160, 48)]) {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Center(
          child:
              ScoutlyLoadingIndicator(width: size.width, height: size.height),
        ),
      ));
      final artwork =
          tester.getRect(find.byKey(const ValueKey('camel-artwork')));
      final rider = artwork.left +
          artwork.width * WalkingRider.riderX / WalkingRider.side;
      // The dots are in the middle of the indicator.
      final dots = tester.getRect(find.byType(ScoutlyLoadingIndicator));
      expect(rider, closeTo(dots.center.dx, 0.01));
      // The head of the camel, at 505 of 512, stays inside.
      expect(artwork.left + artwork.width * 505 / WalkingRider.side,
          lessThanOrEqualTo(dots.right));
    }
  });

  testWidgets('pull-to-refresh uses the camel loader', (tester) async {
    final refresh = Completer<bool>();
    var refreshStarted = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: ScoutlyRefreshIndicator(
          onRefresh: () {
            refreshStarted = true;
            return refresh.future;
          },
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            children: const [SizedBox(height: 80)],
          ),
        ),
      ),
    );

    await tester.dragFrom(const Offset(200, 5), const Offset(0, 400));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(refreshStarted, isTrue);
    expect(find.byType(ScoutlyLoadingIndicator), findsOneWidget);
    refresh.complete(true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ScoutlyLoadingIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
