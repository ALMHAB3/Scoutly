import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/auth/views/widgets/auth_hero_scene.dart';
import 'package:scoutly/global_widgets/camel_gait.dart';
import 'package:scoutly/global_widgets/herd_camel.dart';

void main() {
  Future<void> open(WidgetTester tester, {bool still = false}) =>
      tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: const AuthHeroScene(),
        ),
      ));

  /// The left top of every camel on the screen, and its feet on the ground.
  Map<String, ({Offset corner, Map<CamelLeg, Offset> feet})> herd(
      WidgetTester tester) {
    final herd = <String, ({Offset corner, Map<CamelLeg, Offset> feet})>{};
    for (final element in find.byType(HerdCamel).evaluate()) {
      final camel = element.widget as HerdCamel;
      final box = element.renderObject! as RenderBox;
      final gait = HerdCamel.gaitOn(camel.slope);
      herd[camel.asset] = (
        corner: box.localToGlobal(Offset.zero),
        feet: {
          for (final leg in CamelLeg.values)
            if (gait.leg(leg, camel.strides) case final pose
                when pose.isPlanted)
              leg: box.localToGlobal(pose.foot * (box.size.width / 88)),
        },
      );
    }
    return herd;
  }

  List<double> strides(WidgetTester tester) => [
        for (final camel
            in tester.widgetList<HerdCamel>(find.byType(HerdCamel)))
          camel.strides,
      ];

  testWidgets('the herd walks its trail without slipping', (tester) async {
    await open(tester);
    await tester.pump(const Duration(milliseconds: 100));
    var stood = 0;
    for (var step = 0; step < 30; step++) {
      final before = herd(tester);
      expect(before, hasLength(7));
      await tester.pump(const Duration(milliseconds: 100));
      final now = herd(tester);
      for (final asset in before.keys) {
        final way = now[asset]!.corner - before[asset]!.corner;
        if (way.dx < 0) continue; // starts the trail again
        expect(way.distance, greaterThan(0.5));
        for (final MapEntry(key: leg, value: foot)
            in before[asset]!.feet.entries) {
          final next = now[asset]!.feet[leg];
          if (next == null) continue;
          expect((next - foot).distance, lessThan(0.01), reason: '$asset $leg');
          stood++;
        }
      }
    }
    expect(stood, greaterThan(300));
  });

  testWidgets('the camels of the herd are not in step', (tester) async {
    await open(tester);
    await tester.pump(const Duration(milliseconds: 100));
    final parts = {for (final s in strides(tester)) (s % 1).toStringAsFixed(1)};
    expect(parts.length, greaterThan(4));
  });

  testWidgets('the herd stands still with reduced motion', (tester) async {
    await open(tester, still: true);
    final corners = [for (final c in herd(tester).values) c.corner];
    final before = strides(tester);
    expect(corners, hasLength(7));
    await tester.pump(const Duration(seconds: 1));
    expect([for (final c in herd(tester).values) c.corner], corners);
    expect(strides(tester), before);
  });
}
