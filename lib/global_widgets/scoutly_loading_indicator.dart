import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../l10n/app_localizations.dart';

/// Scoutly's compact loading animation: an articulated walking camel followed
/// by five travelling dots. Its preferred size is intentionally spinner-sized;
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
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final semanticLabel =
        widget.semanticLabel ?? AppLocalizations.of(context).loadingStatus;
    final walkingCamel = Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          key: const ValueKey('camel-artwork'),
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/images/camel_rider_loader.png',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
            _AnimatedCamelLeg(
              animation: _controller,
              asset: 'assets/images/camel_rider_leg_1.png',
              pivot: const Alignment(-0.63, 0.35),
              phaseOffset: 0,
            ),
            _AnimatedCamelLeg(
              animation: _controller,
              asset: 'assets/images/camel_rider_leg_2.png',
              pivot: const Alignment(-0.45, 0.35),
              phaseOffset: math.pi,
            ),
            _AnimatedCamelLeg(
              animation: _controller,
              asset: 'assets/images/camel_rider_leg_3.png',
              pivot: const Alignment(0.07, 0.35),
              phaseOffset: math.pi,
            ),
            _AnimatedCamelLeg(
              animation: _controller,
              asset: 'assets/images/camel_rider_leg_4.png',
              pivot: const Alignment(0.23, 0.35),
              phaseOffset: 0,
            ),
          ],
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
                    animation: _controller,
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

class _AnimatedCamelLeg extends StatelessWidget {
  const _AnimatedCamelLeg({
    required this.animation,
    required this.asset,
    required this.pivot,
    required this.phaseOffset,
  });

  final Animation<double> animation;
  final String asset;
  final Alignment pivot;
  final double phaseOffset;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          final phase = animation.value * math.pi * 2 + phaseOffset;
          return Transform.rotate(
            key: ValueKey(asset),
            alignment: pivot,
            angle: math.sin(phase) * 0.26,
            child: child,
          );
        },
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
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
