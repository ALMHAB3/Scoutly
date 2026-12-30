import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../l10n/app_localizations.dart';
import 'walking_rider.dart';

/// Scoutly's compact loading animation: a walking camel with its rider above
/// five travelling dots. Its preferred size is intentionally spinner-sized;
/// tighter parent constraints are respected for inline and button use.
class ScoutlyLoadingIndicator extends StatefulWidget {
  const ScoutlyLoadingIndicator({
    super.key,
    this.width,
    this.height,
    this.color = AppColors.primary,
    this.semanticLabel,
  });

  final double? width;
  final double? height;
  final Color color;
  final String? semanticLabel;

  @override
  State<ScoutlyLoadingIndicator> createState() =>
      _ScoutlyLoadingIndicatorState();
}

class _ScoutlyLoadingIndicatorState extends State<ScoutlyLoadingIndicator>
    with SingleTickerProviderStateMixin {
  /// The dots pass three times while the camel takes two strides.
  static const _dotRounds = 3;
  static const _strides = 2;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050 * _dotRounds),
  )..repeat();

  late final Animation<double> _stride =
      _controller.drive(Tween(begin: 0, end: _strides.toDouble()));
  late final Animation<double> _dots =
      _controller.drive(Tween(begin: 0, end: _dotRounds.toDouble()));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final semanticLabel =
        widget.semanticLabel ?? AppLocalizations.of(context).loadingStatus;
    // The rider, and not the whole camel, is right above the dots.
    final walkingCamel = Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: FractionalTranslation(
          translation:
              const Offset(0.5 - WalkingRider.riderX / WalkingRider.side, 0),
          child: WalkingRider(
              key: const ValueKey('camel-artwork'), stride: _stride),
        ),
      ),
    );
    final coloredCamel = widget.color == AppColors.primary
        ? walkingCamel
        : ColorFiltered(
            colorFilter: ColorFilter.mode(widget.color, BlendMode.srcIn),
            child: walkingCamel,
          );
    return Semantics(
      label: semanticLabel,
      liveRegion: true,
      child: ExcludeSemantics(
        child: SizedBox(
          width: widget.width ?? 36,
          height: widget.height ?? 36,
          child: Column(
            children: [
              Expanded(
                flex: 84,
                child: coloredCamel,
              ),
              Expanded(
                flex: 16,
                child: CustomPaint(
                  painter: _LoadingDotsPainter(
                    animation: _dots,
                    color: widget.color,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingDotsPainter extends CustomPainter {
  const _LoadingDotsPainter({required this.animation, required this.color})
      : super(repaint: animation);

  final Animation<double> animation;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = math.min(size.width / 48, size.height / 10);
    final dotRadius = 2.5 * scale;
    final spacing = 8.0 * scale;
    final startX = (size.width - spacing * 4) / 2;
    final y = size.height / 2;

    // Five dots advance one after another beneath the animated camel.
    for (var i = 0; i < 5; i++) {
      final progress = (animation.value * 5 - i) % 5;
      final distanceFromFront = math.min(progress, 5 - progress);
      final alpha = (1 - distanceFromFront / 2.5).clamp(0.22, 1.0).toDouble();
      canvas.drawCircle(
        Offset(startX + i * spacing, y),
        dotRadius,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LoadingDotsPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.animation != animation;
}
