import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/splash/views/widgets/herd_camel.dart';
import 'package:scoutly/global_widgets/camel_gait.dart';

void main() {
  test('the feet of a camel stand still on the sand while it moves on', () {
    const width = 61.0, scale = width / 88;
    double onSand(double walked) {
      final strides = HerdCamel.stridesAfter(walked, width: width);
      final foot = HerdCamel.gait.leg(CamelLeg.nearHind, strides).foot;
      return walked + foot.dx * scale;
    }

    // It lands at the start of a stride and stands for more than half of it.
    final stride = HerdCamel.gait.strideLength * scale;
    for (final part in [.1, .25, .4, .55]) {
      expect(onSand(stride * part), closeTo(onSand(0), 1e-6));
    }
    expect(HerdCamel.stridesAfter(stride, width: width), closeTo(1, 1e-9));
    // A calf takes more strides for the same way.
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
