import 'package:flutter/material.dart';

import 'camel_gait.dart';

/// A camel of a herd on its way to the right. Its picture has straight
/// legs, so only the body is taken from it; the legs and the shadow are drawn.
class HerdCamel extends StatelessWidget {
  const HerdCamel({
    super.key,
    required this.asset,
    required this.strides,
    this.slope = 0,
  });

  final String asset;

  /// How many strides it has taken, see [stridesAfter].
  final double strides;

  /// How far down it gets for each step to the right.
  final double slope;

  /// The pictures differ in size, not in shape: this is the common one.
  static const _picture = Size(88, 112);
  static const _feet = Offset(33.5, 76.25);

  /// Where a camel [width] wide is drawn when it stands at [point], the middle
  /// of its four feet.
  static Rect rectAt(Offset point, {required double width}) {
    final scale = width / _picture.width;
    return point - _feet * scale & _picture * scale;
  }

  static CamelGait gaitOn(double slope) => CamelGait(
        hindHip: const Offset(18.5, 43),
        frontHip: const Offset(44.5, 57.5),
        hindGround: 67.5,
        frontGround: 83,
        reach: 8.7,
        lift: 5,
        bob: 0.6,
        farSide: const Offset(4, 2),
        slope: slope,
      );

  /// The strides of a camel that is drawn [width] wide and got [distance] to
  /// the right.
  static double stridesAfter(double distance, {required double width}) =>
      distance / (gaitOn(0).strideLength * width / _picture.width);

  @override
  Widget build(BuildContext context) {
    final gait = gaitOn(slope);
    final body = gait.body(strides);
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox.fromSize(
        size: _picture,
        child: CustomPaint(
          painter: _LegsPainter(gait, strides, isNear: false),
          foregroundPainter: _LegsPainter(gait, strides, isNear: true),
          child: Transform.translate(
            offset: body.offset,
            child: Transform.rotate(
              angle: body.tilt,
              child: ClipPath(
                clipper: const _BodyClipper(),
                child: Image(
                  image: AssetImage(asset),
                  fit: BoxFit.fill,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// All of the picture above the belly.
class _BodyClipper extends CustomClipper<Path> {
  const _BodyClipper();

  @override
  Path getClip(Size size) => Path()
    ..addPolygon(const [
      Offset.zero,
      Offset(0, 36.5),
      Offset(12, 36.5),
      Offset(17, 42),
      Offset(20, 43.5),
      Offset(24, 47),
      Offset(30, 50.5),
      Offset(41, 56.5),
      Offset(47, 60),
      Offset(47, 63),
      Offset(61, 63),
      Offset(61, 54),
      Offset(88, 54),
      Offset(88, 0),
    ], true);

  @override
  bool shouldReclip(_BodyClipper oldClipper) => false;
}

/// The legs of one side; those of the far side with the shadow.
class _LegsPainter extends CustomPainter {
  const _LegsPainter(this.gait, this.strides, {required this.isNear});

  final CamelGait gait;
  final double strides;
  final bool isNear;

  static const _shape = (hip: 3.3, knee: 2.1, foot: 1.7);
  static final _hoof = Path()
    ..addPolygon(const [
      Offset(-2, -0.9),
      Offset(2, 0.7),
      Offset(2.6, 3),
      Offset(-2.2, 1.1),
    ], true);

  @override
  void paint(Canvas canvas, Size size) {
    if (!isNear) {
      canvas
        ..save()
        ..translate(46, 89.5)
        ..rotate(0.525)
        ..drawOval(
            Rect.fromCenter(center: Offset.zero, width: 72, height: 11.5),
            Paint()..color = const Color(0x338C692D))
        ..restore();
    }
    for (final leg in CamelLeg.values) {
      if (leg.isNear != isNear) continue;
      final pose = gait.leg(leg, strides);
      canvas
        ..drawPath(
            camelLegPath(pose, _shape),
            Paint()
              ..color =
                  isNear ? const Color(0xFFD9AE74) : const Color(0xFFB98B52))
        ..save()
        ..translate(pose.foot.dx, pose.foot.dy)
        ..rotate(pose.toeDrop)
        ..drawPath(
            _hoof,
            Paint()
              ..color =
                  isNear ? const Color(0xFF916C3D) : const Color(0xFF7A5A32))
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_LegsPainter oldDelegate) =>
      oldDelegate.strides != strides || oldDelegate.gait.slope != gait.slope;
}
