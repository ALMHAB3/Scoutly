import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/city_names.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_search.dart';

/// The searched route above the results.
class FlightRouteHeader extends StatelessWidget {
  final FlightSearchParams params;
  final String? duration;
  final VoidCallback onFilter;
  final VoidCallback onBack;
  final AppLocalizations l10n;

  const FlightRouteHeader({super.key, 
    required this.params,
    required this.duration,
    required this.onFilter,
    required this.onBack,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).toString();
    final routeDateText =
        DateFormat('dd MMM yyyy', locale).format(params.departureDate);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 7, 12, 18),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(30),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.2),
            blurRadius: 22,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -24,
            top: 20,
            child: Icon(
              Icons.public_rounded,
              size: 144,
              color: AppColors.white.withValues(alpha: 0.035),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: l10n.goBack,
                    onPressed: onBack,
                    style: IconButton.styleFrom(
                      foregroundColor: AppColors.white,
                      backgroundColor: AppColors.white.withValues(alpha: 0.14),
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  ),
                  Expanded(
                    child: Text(
                      l10n.flightSelectTitle,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.searchFlights,
                    onPressed: onFilter,
                    style: IconButton.styleFrom(
                      foregroundColor: AppColors.white,
                      backgroundColor: AppColors.white.withValues(alpha: 0.14),
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.tune_rounded, size: 19),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: _RouteEndpoint(
                      city: params.originCity,
                      code: params.originCode,
                      alignEnd: false,
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: _RouteArc(
                      duration: duration,
                      date: routeDateText,
                    ),
                  ),
                  Expanded(
                    child: _RouteEndpoint(
                      city: params.destinationCity,
                      code: params.destinationCode,
                      alignEnd: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RouteEndpoint extends StatelessWidget {
  final String city;
  final String code;
  final bool alignEnd;

  const _RouteEndpoint({
    required this.city,
    required this.code,
    required this.alignEnd,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveAlignEnd =
        alignEnd != (Directionality.of(context) == TextDirection.rtl);
    return Column(
      crossAxisAlignment:
          effectiveAlignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: effectiveAlignEnd
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          child: Text(
            code,
            maxLines: 1,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 34,
              height: 1.05,
              letterSpacing: 0.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          localizedCityName(city, AppLocalizations.of(context)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.white.withValues(alpha: 0.78),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _RouteArc extends StatelessWidget {
  final String? duration;
  final String date;

  const _RouteArc({required this.duration, required this.date});

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (duration != null)
          Text(
            duration!,
            maxLines: 1,
            style: TextStyle(
              color: AppColors.white.withValues(alpha: 0.78),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        Text(
          date,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 31,
          width: double.infinity,
          child: CustomPaint(
            painter: _RouteLinePainter(
              color: AppColors.white.withValues(alpha: 0.78),
              rtl: rtl,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Transform.rotate(
                angle: rtl ? 3.141592653589793 : 0,
                child: const Icon(
                  Icons.flight_rounded,
                  size: 16,
                  color: AppColors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RouteLinePainter extends CustomPainter {
  final Color color;
  final bool rtl;

  const _RouteLinePainter({required this.color, required this.rtl});

  @override
  void paint(Canvas canvas, Size size) {
    final startX = rtl ? size.width - 2 : 2.0;
    final endX = rtl ? 2.0 : size.width - 2;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(startX, size.height - 2)
      ..quadraticBezierTo(
        size.width / 2,
        -size.height * 0.25,
        endX,
        size.height - 2,
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      const dashLength = 4.0;
      const gapLength = 3.5;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(
            distance,
            (distance + dashLength).clamp(0, metric.length),
          ),
          paint,
        );
        distance += dashLength + gapLength;
      }
    }
    final pointPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(startX, size.height - 2), 2.2, pointPaint);
    canvas.drawCircle(Offset(endX, size.height - 2), 2.2, pointPaint);
  }

  @override
  bool shouldRepaint(covariant _RouteLinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.rtl != rtl;
}
