import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import 'camel_gait.dart';

/// A camel that walks on the spot with its rider. [stride] counts the strides.
class WalkingRider extends StatelessWidget {
  const WalkingRider({super.key, required this.stride});

  final Animation<double> stride;

  /// The side of the square that the camel is drawn in.
  static const side = 512.0;

  /// Where the rider sits, left of the middle.
  static const riderX = 213.0;

  static const gait = CamelGait(
    hindHip: Offset(120, 318),
    frontHip: Offset(300, 318),
    hindGround: 480,
    frontGround: 480,
    reach: 50,
    lift: 34,
    bob: 4,
  );
  static const legShape = (hip: 26.0, knee: 13.0, foot: 7.5);
  static const neck = Offset(364, 247);

  /// The far legs are paler, so that the legs can be told apart.
  static const farOpacity = 0.55;

  /// The foot around its joint, on the ground when it is not turned.
  static final footShape = Path()
    ..moveTo(-7.5, -5)
    ..lineTo(7.5, -5)
    ..quadraticBezierTo(9, 5, 19, 10)
    ..quadraticBezierTo(27, 15, 26, 20)
    ..quadraticBezierTo(25, 22, 22, 22)
    ..lineTo(-3, 22)
    ..quadraticBezierTo(-10, 21, -10, 13)
    ..close();

  static Matrix4 _around(Offset point, double angle) =>
      Matrix4.translationValues(point.dx, point.dy, 0)
        ..rotateZ(angle)
        ..translateByDouble(-point.dx, -point.dy, 0, 1);

  /// From where the body was drawn to where it is.
  static Matrix4 bodyTransform(CamelBodyPose body) =>
      Matrix4.translationValues(body.offset.dx, body.offset.dy, 0)
        ..multiply(_around((gait.hindHip + gait.frontHip) / 2, body.tilt));

  @override
  Widget build(BuildContext context) => FittedBox(
        child: SizedBox.square(
          dimension: side,
          child: CustomPaint(
            painter: _LegsPainter(stride),
            child: AnimatedBuilder(
              animation: stride,
              child: _part('body'),
              builder: (context, bodyPicture) {
                final body = gait.body(stride.value);
                return Transform(
                  transform: bodyTransform(body),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      bodyPicture!,
                      Transform(
                        transform: _around(neck, body.nod),
                        child: _part('neck'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );

  static Widget _part(String name) => Image.asset(
        'assets/images/camel_rider_$name.png',
        filterQuality: FilterQuality.medium,
      );
}

class _LegsPainter extends CustomPainter {
  const _LegsPainter(this.stride) : super(repaint: stride);

  final Animation<double> stride;

  @override
  void paint(Canvas canvas, Size size) {
    for (final leg in CamelLeg.values) {
      final pose = WalkingRider.gait.leg(leg, stride.value);
      final foot = Matrix4.translationValues(pose.foot.dx, pose.foot.dy, 0)
        ..rotateZ(pose.toeDrop);
      canvas.drawPath(
        camelLegPath(pose, WalkingRider.legShape)
          ..addPath(WalkingRider.footShape, Offset.zero, matrix4: foot.storage),
        Paint()
          ..color = AppColors.primary
              .withValues(alpha: leg.isNear ? 1 : WalkingRider.farOpacity),
      );
    }
  }

  @override
  bool shouldRepaint(_LegsPainter oldDelegate) => oldDelegate.stride != stride;
}
