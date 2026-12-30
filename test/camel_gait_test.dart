import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/global_widgets/camel_gait.dart';

void main() {
  const gait = CamelGait(
    hindHip: Offset(118, 318),
    frontHip: Offset(300, 318),
    hindGround: 480,
    frontGround: 480,
    reach: 50,
    lift: 34,
    bob: 4,
  );
  const steps = 400;
  Iterable<double> stride() => Iterable.generate(steps, (i) => i / steps);
  double hipX(CamelLeg leg) => leg.isHind ? 118 : 300;

  test('a foot on the ground stays where it was put', () {
    for (final leg in CamelLeg.values) {
      for (final t in stride()) {
        final now = gait.leg(leg, t), next = gait.leg(leg, t + 1 / steps);
        if (!now.isPlanted || !next.isPlanted) continue;
        expect(now.foot.dy, closeTo(480, 1e-6));
        // The camel moves on by this much meanwhile.
        final onGround = next.foot.dx - now.foot.dx + gait.strideLength / steps;
        expect(onGround, closeTo(0, 1e-6), reason: '$leg $t');
      }
    }
  });

  test('a foot is lifted on its way forward, and lands ahead of the body', () {
    for (final leg in CamelLeg.values) {
      final feet = [for (final t in stride()) gait.leg(leg, t)];
      final highest = feet.map((pose) => pose.foot.dy).reduce(math.min);
      expect(highest, closeTo(480 - 34, 1));
      final x = feet.map((pose) => pose.foot.dx - hipX(leg));
      expect(x.reduce(math.max), greaterThan(40));
      expect(x.reduce(math.min), lessThan(-40));
    }
  });

  test('the legs of one side go together, the two sides take turns', () {
    double landing(CamelLeg leg) => stride().firstWhere((t) =>
        gait.leg(leg, t).isPlanted && !gait.leg(leg, t - 1 / steps).isPlanted);
    double after(CamelLeg first, CamelLeg second) =>
        (landing(second) - landing(first)) % 1;

    expect(after(CamelLeg.nearHind, CamelLeg.nearFront),
        inInclusiveRange(.05, .2));
    expect(
        after(CamelLeg.farHind, CamelLeg.farFront), inInclusiveRange(.05, .2));
    expect(after(CamelLeg.nearHind, CamelLeg.farHind), closeTo(.5, .01));
  });

  test('two feet or more carry the camel all the time', () {
    for (final t in stride()) {
      expect(CamelLeg.values.where((leg) => gait.leg(leg, t).isPlanted).length,
          greaterThanOrEqualTo(2),
          reason: '$t');
    }
  });

  test('bones keep their length; hocks bend back and knees forward', () {
    for (final leg in CamelLeg.values) {
      final first = gait.leg(leg, 0);
      final upper = (first.knee - first.hip).distance;
      final lower = (first.foot - first.knee).distance;
      for (final t in stride()) {
        final pose = gait.leg(leg, t);
        expect((pose.knee - pose.hip).distance, closeTo(upper, 1e-6));
        expect((pose.foot - pose.knee).distance, closeTo(lower, 1e-6));
        // Which side of the line from hip to foot the joint is on.
        final line = pose.foot - pose.hip, joint = pose.knee - pose.hip;
        final side = line.dx * joint.dy - line.dy * joint.dx;
        expect(leg.isHind ? side : -side, greaterThan(0), reason: '$leg $t');
      }
    }
  });

  test(
      'on a way that goes down the feet follow it, and the legs bend as before',
      () {
    const slope = 0.5;
    const down = CamelGait(
      hindHip: Offset(118, 318),
      frontHip: Offset(300, 318),
      hindGround: 480,
      frontGround: 480,
      reach: 50,
      lift: 34,
      bob: 4,
      slope: slope,
    );
    for (final leg in CamelLeg.values) {
      for (final t in stride()) {
        final level = gait.leg(leg, t), pose = down.leg(leg, t);
        Offset onWay(Offset p) =>
            Offset(p.dx, p.dy + slope * (p.dx - hipX(leg)));
        expect(pose.hip, level.hip);
        expect((pose.knee - onWay(level.knee)).distance, closeTo(0, 1e-9));
        expect((pose.foot - onWay(level.foot)).distance, closeTo(0, 1e-9));
      }
    }
    // The way is longer than it looks from the side.
    expect(down.strideLength,
        closeTo(gait.strideLength * math.sqrt(1 + slope * slope), 1e-9));
  });

  test('the walk repeats without a jump', () {
    for (final t in stride()) {
      expect((gait.body(t).offset - gait.body(t + 1).offset).distance,
          closeTo(0, 1e-9));
      for (final leg in CamelLeg.values) {
        final now = gait.leg(leg, t), next = gait.leg(leg, t + 1 / steps);
        expect(
            (gait.leg(leg, t + 1).foot - now.foot).distance, closeTo(0, 1e-6));
        expect((next.foot - now.foot).distance, lessThan(2));
        expect((next.knee - now.knee).distance, lessThan(3));
      }
    }
  });

  test('the body rises over the standing legs, twice in a stride', () {
    double height(double t) => -gait.body(t).offset.dy;
    for (final t in stride()) {
      expect(height(t), closeTo(height(t + .5), 1e-9));
      expect(height(t).abs(), lessThanOrEqualTo(4));
    }
    // Lowest when both sides carry it.
    final lowest = stride().reduce((a, b) => height(b) < height(a) ? b : a);
    expect(
        CamelLeg.values.where((leg) => gait.leg(leg, lowest).isPlanted).length,
        greaterThanOrEqualTo(3));
  });
}
