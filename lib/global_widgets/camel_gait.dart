import 'dart:math' as math;
import 'dart:ui';

/// The near legs are on the side of the viewer; they are drawn last.
enum CamelLeg {
  farHind,
  farFront,
  nearHind,
  nearFront;

  bool get isHind => this == nearHind || this == farHind;
  bool get isNear => this == nearHind || this == nearFront;
}

/// The joints of a leg. [toeDrop] is how far the foot hangs down, in radians.
typedef CamelLegPose = ({
  Offset hip,
  Offset knee,
  Offset foot,
  double toeDrop,
  bool isPlanted,
});

/// Where the body is, against where it was drawn: moved, then tilted around
/// the middle between the hips. [nod] turns the neck. Angles are in radians.
typedef CamelBodyPose = ({Offset offset, double tilt, double nod});

/// How a camel walks to the right, in the units of its picture.
///
/// A camel paces: the two legs of one side go together, the front one just
/// after the hind one, and then those of the other side. A foot stands still
/// on the ground while the body moves over it, then swings forward with a
/// bent knee. The time of a stride runs from 0 to 1, and starts again.
class CamelGait {
  const CamelGait({
    required this.hindHip,
    required this.frontHip,
    required this.hindGround,
    required this.frontGround,
    required this.reach,
    required this.lift,
    required this.bob,
    this.farSide = Offset.zero,
    this.slope = 0,
  });

  final Offset hindHip;
  final Offset frontHip;

  /// The height of the foot joint while the foot is on the ground.
  final double hindGround;
  final double frontGround;

  /// How far ahead of the hip a foot lands, and how far behind it leaves.
  final double reach;

  /// How high a foot is lifted, and how far the hips go up and down.
  final double lift;
  final double bob;

  /// How far the legs of the other side are from those of the near side.
  final Offset farSide;

  /// How far down the way goes in the picture for each step to the right.
  final double slope;

  /// The part of a stride that a foot is on the ground.
  static const _standing = 0.62;

  /// The front leg follows the hind one of its side after this.
  static const _frontLag = 0.12;

  /// The middle of the time that both hind feet are on the ground.
  static const _bothStand = (_standing - 0.5) / 2;

  /// How far the camel gets with one stride.
  double get strideLength =>
      2 * reach / _standing * math.sqrt(1 + slope * slope);

  double _hipDrop(double t, {required bool isHind}) =>
      bob * math.cos(4 * math.pi * (t - _bothStand - (isHind ? 0 : _frontLag)));

  CamelBodyPose body(double t) {
    final hind = _hipDrop(t, isHind: true);
    final front = _hipDrop(t, isHind: false);
    return (
      offset: Offset(0, (hind + front) / 2),
      tilt: math.atan2(front - hind, frontHip.dx - hindHip.dx),
      nod: 0.05 * math.sin(4 * math.pi * (t - _frontLag)),
    );
  }

  CamelLegPose leg(CamelLeg leg, double t) {
    final isHind = leg.isHind;
    final side = leg.isNear ? Offset.zero : farSide;
    final rest = (isHind ? hindHip : frontHip) + side;
    final ground = (isHind ? hindGround : frontGround) + side.dy;
    final hip = rest + Offset(0, _hipDrop(t, isHind: isHind));

    final phase = (t - (leg.isNear ? 0 : 0.5) - (isHind ? 0 : _frontLag)) % 1.0;
    final isPlanted = phase < _standing;
    var foot = Offset(rest.dx + reach * (1 - 2 * phase / _standing), ground);
    var toeDrop = 0.0;
    if (!isPlanted) {
      final swing = (phase - _standing) / (1 - _standing);
      foot = Offset(
        rest.dx + reach * _forward(swing),
        ground - lift * math.pow(math.sin(math.pi * swing), 1.3),
      );
      toeDrop = 0.9 * math.sin(math.pi * swing) * (1 - swing);
    }
    // The legs are worked out on level ground, seen from the side. A way that
    // goes down in the picture takes them with it.
    Offset onWay(Offset point) =>
        point + Offset(0, slope * (point.dx - rest.dx));
    return (
      hip: hip,
      knee: onWay(_knee(hip, foot, ground - rest.dy, isHind: isHind)),
      foot: onWay(foot),
      toeDrop: toeDrop,
      isPlanted: isPlanted,
    );
  }

  /// From -1 to 1 while a foot swings forward. It leaves and lands with the
  /// speed of the ground, so that it neither slips nor stops short.
  static double _forward(double s) {
    const speed = -2 * (1 - _standing) / _standing;
    final s2 = s * s, s3 = s2 * s;
    return -(2 * s3 - 3 * s2 + 1) +
        (s3 - 2 * s2 + s) * speed +
        (-2 * s3 + 3 * s2) +
        (s3 - s2) * speed;
  }

  /// Both bones of a leg are equally long, together just enough for a foot
  /// that lands or leaves and for one that is under its hip, so that a leg is
  /// nearly straight while it stands. Hocks bend back, knees bend forward.
  Offset _knee(Offset hip, Offset foot, double height, {required bool isHind}) {
    final landing = height - bob * math.cos(4 * math.pi * _bothStand);
    final bone = 0.501 *
        math.max(height + bob, math.sqrt(reach * reach + landing * landing));
    final line = foot - hip;
    final half = line.distance / 2;
    final bend = math.sqrt(math.max(0, bone * bone - half * half));
    final back = Offset(-line.dy, line.dx) / line.distance;
    return hip + line / 2 + back * (isHind ? bend : -bend);
  }
}

/// The thickness of a leg: half its width at the hip, the knee and the foot
/// joint.
typedef CamelLegShape = ({double hip, double knee, double foot});

/// The outline of the leg in [pose], without its foot.
Path camelLegPath(CamelLegPose pose, CamelLegShape shape) => Path()
  ..addPath(_taper(pose.hip, shape.hip, pose.knee, shape.knee), Offset.zero)
  ..addPath(_taper(pose.knee, shape.knee, pose.foot, shape.foot), Offset.zero);

/// A round-ended bone from [a] to [b], drawn clockwise.
Path _taper(Offset a, double radiusA, Offset b, double radiusB) {
  final line = b - a;
  final side = math.acos((radiusA - radiusB) / line.distance);
  return Path()
    ..arcTo(Rect.fromCircle(center: b, radius: radiusB), line.direction - side,
        2 * side, true)
    ..arcTo(Rect.fromCircle(center: a, radius: radiusA), line.direction + side,
        2 * math.pi - 2 * side, false)
    ..close();
}
