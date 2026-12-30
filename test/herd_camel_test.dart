import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/global_widgets/camel_gait.dart';
import 'package:scoutly/global_widgets/herd_camel.dart';

void main() {
  const width = 61.0, scale = width / 88;

  for (final slope in [0.0, 0.52]) {
    test('the feet stand still on the sand while a camel moves on: $slope', () {
      final way = Offset(1, slope) / math.sqrt(1 + slope * slope);
      double strides(double walked) =>
          HerdCamel.stridesAfter(walked, width: width, slope: slope);
      Offset onSand(CamelLeg leg, double walked) =>
          way * walked +
          HerdCamel.gaitOn(slope).leg(leg, strides(walked)).foot * scale;

      // A hind foot lands at the start of a stride and stands for more than
      // half of it.
      final stride = HerdCamel.gaitOn(slope).strideLength * scale;
      for (final part in [.1, .25, .4, .55]) {
        final moved = onSand(CamelLeg.nearHind, stride * part) -
            onSand(CamelLeg.nearHind, 0);
        expect(moved.distance, closeTo(0, 1e-6));
      }
      expect(strides(stride), closeTo(1, 1e-9));
    });
  }

  test('a calf takes more strides for the same way', () {
    expect(HerdCamel.stridesAfter(100, width: width / 2),
        greaterThan(HerdCamel.stridesAfter(100, width: width)));
  });

  testWidgets('a camel keeps its place and size at every step', (tester) async {
    for (final strides in [0.0, .3, .7, 1.4]) {
      await tester.pumpWidget(Center(
        child: SizedBox(
          width: 61,
          height: 78,
          child: HerdCamel(
              asset: 'assets/images/auth_camel_3.png', strides: strides),
        ),
      ));
      expect(tester.getSize(find.byType(HerdCamel)), const Size(61, 78));
      expect(tester.takeException(), isNull);
    }
  });
}
