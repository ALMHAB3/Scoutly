import 'package:flutter/material.dart';
import '../core/constants/app_colors.dart';

/// شعار سكاوتلي — الطريق الساحلي على شكل حرف S، البحر فوقه والأسقف
/// القرميدية تحته. النسخة المتجهة في docs/design/logo/mark.svg.
class AppLogo extends StatelessWidget {
  /// Side of the square badge.
  final double size;

  const AppLogo({super.key, this.size = 48});

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: const _CoastalRoadPainter(),
      );
}

class _CoastalRoadPainter extends CustomPainter {
  const _CoastalRoadPainter();

  static const double _grid = 512; // the SVG's own coordinates
  static const double _dash = 34;
  static const double _gap = 26;

  /// Below this size the lane dashes blur into the road, so they are left out.
  static const double _minDashedSize = 32;

  static Path _road() => Path()
    ..moveTo(560, 130)
    ..lineTo(226, 130)
    ..arcToPoint(const Offset(226, 256),
        radius: const Radius.circular(63), clockwise: false)
    ..lineTo(286, 256)
    ..arcToPoint(const Offset(286, 382), radius: const Radius.circular(63))
    ..lineTo(-48, 382);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _grid);
    canvas.clipRRect(RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, _grid, _grid), const Radius.circular(116)));

    canvas.drawPaint(Paint()..color = AppColors.primary);
    final road = _road();
    final land = Path.from(road)
      ..lineTo(-48, 560)
      ..lineTo(560, 560)
      ..close();
    canvas.drawPath(land, Paint()..color = AppColors.accentOrange);
    canvas.drawPath(
      road,
      Paint()
        ..color = AppColors.background
        ..style = PaintingStyle.stroke
        ..strokeWidth = 74,
    );

    if (size.width >= _minDashedSize) {
      final lane = Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9;
      for (final metric in road.computeMetrics()) {
        for (var d = -8.0; d < metric.length; d += _dash + _gap) {
          canvas.drawPath(metric.extractPath(d, d + _dash), lane);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CoastalRoadPainter old) => false;
}
