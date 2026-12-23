import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/constants/app_colors.dart';
import 'package:scoutly/global_widgets/ui/ui.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  final hi = x > y ? x : y, lo = x > y ? y : x;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final mode in Brightness.values) {
    testWidgets('text and icon colours stay readable in ${mode.name} mode',
        (tester) async {
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: mode),
        home: Builder(builder: (c) {
          context = c;
          return const SizedBox();
        }),
      ));
      for (final surface in [context.uiSurface, context.uiPageBackground]) {
        for (final color in [
          context.uiInk,
          context.uiMuted,
          context.uiPrimary,
          context.uiDanger,
          context.uiSuccess,
          context.uiWarning,
        ]) {
          expect(_contrast(color, surface), greaterThanOrEqualTo(4.5));
        }
      }
      for (final color in [
        AppColors.primary,
        AppColors.accentTeal,
        AppColors.accentPurple,
        AppColors.accentOrange,
        AppColors.accentGreen,
        AppColors.accentRed,
      ]) {
        expect(_contrast(context.uiAccent(color), context.uiSurface),
            greaterThanOrEqualTo(4.5));
      }
    });
  }

  testWidgets('a chip and an empty-state action have 48 px tap targets',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          AppChip(label: 'All', selected: true, onTap: () {}),
          Expanded(
            child: AppEmptyState(
              icon: Icons.search,
              title: 'Nothing here',
              actions: [
                AppButton.label(
                    text: 'Search', expand: false, onPressed: () {}),
              ],
            ),
          ),
        ]),
      ),
    ));
    expect(tester.getSize(find.byType(AppChip)).height,
        greaterThanOrEqualTo(48));
    expect(tester.getSize(find.byType(AppButton)).height,
        greaterThanOrEqualTo(48));
  });
}
