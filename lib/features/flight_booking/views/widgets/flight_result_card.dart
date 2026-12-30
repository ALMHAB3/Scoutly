import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/city_names.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_model.dart';
import '../flight_labels.dart';

/// A found flight as a ticket.
class FlightResultCard extends StatelessWidget {
  final FlightModel flight;

  /// For one traveler, in the currency of the flight.
  final double price;

  /// Null when there are not enough seats.
  final VoidCallback? onSelect;

  const FlightResultCard({
    super.key,
    required this.flight,
    required this.price,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : context.uiSurface;
    final border = isDark ? AppColors.darkBorder : context.uiBorder;
    final locale = Localizations.localeOf(context).toString();
    final date = DateFormat('EEE d MMM', locale)
        .format(flight.departureTime)
        .toUpperCase();

    return Opacity(
      opacity: onSelect == null ? 0.65 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: border),
          boxShadow: isDark
              ? const []
              : [
                  BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.055),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Material(
            color: AppColors.transparent,
            child: InkWell(
              onTap: onSelect,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 34,
                          padding: const EdgeInsetsDirectional.only(
                            start: 13,
                            end: 7,
                          ),
                          alignment: AlignmentDirectional.centerStart,
                          color: AppColors.primary,
                          child: Text(
                            flight.airline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: 84,
                        height: 34,
                        alignment: Alignment.center,
                        color: AppColors.primary,
                        child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  date,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ))),
                      ),
                    ],
                  ),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(11, 13, 9, 10),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: _AirportTime(
                                        label: l10n.from.toUpperCase(),
                                        time: flight.departureTime,
                                        code: flight.originCode,
                                        city: flight.originCity,
                                        alignEnd: false,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 3,
                                      child: _FlightTimeline(
                                        duration: flightDuration(
                                          flight.durationMinutes,
                                          l10n,
                                        ),
                                        direct: flight.isDirect,
                                        stops: flight.stops,
                                        l10n: l10n,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: _AirportTime(
                                        label: l10n.to.toUpperCase(),
                                        time: flight.arrivalTime,
                                        code: flight.destinationCode,
                                        city: flight.destinationCity,
                                        alignEnd: true,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 13),
                                Container(height: 1, color: AppColors.divider),
                                if (flight.scheduleNote.isNotEmpty) ...[
                                  const SizedBox(height: 9),
                                  _SampleFlightBadge(text: l10n.sampleFlight),
                                ],
                                const SizedBox(height: 9),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _TicketMetadata(
                                        label: l10n.flightNumber.toUpperCase(),
                                        value: flight.flightNumber,
                                      ),
                                    ),
                                    // Unknown numbers are not shown.
                                    if (flight.seatsAvailable >= 0)
                                      Expanded(
                                        child: _TicketMetadata(
                                          label: l10n.flightSeatsLabel
                                              .toUpperCase(),
                                          value: l10n.seatsLeft(
                                            flight.seatsAvailable,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const _TicketSeparator(),
                        SizedBox(
                          width: 70,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(5, 13, 5, 8),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  l10n.flightFare.toUpperCase(),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: context.uiMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    formatPrice(
                                      context,
                                      price,
                                      from: flight.priceCurrencyCode,
                                    ),
                                    style: TextStyle(
                                      color: context.uiPrimary,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text(
                                  l10n.flightPerPerson,
                                  maxLines: 2,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: context.uiMuted,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                const _TicketBarcode(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AirportTime extends StatelessWidget {
  final String label;
  final DateTime time;
  final String code;
  final String city;
  final bool alignEnd;

  const _AirportTime({
    required this.label,
    required this.time,
    required this.code,
    required this.city,
    required this.alignEnd,
  });

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final alignRight = alignEnd != isRtl;
    final alignment =
        alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: alignment,
      children: [
        Text(
          label,
          style: TextStyle(
            color: context.uiMuted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          code,
          maxLines: 1,
          style: TextStyle(
            color: context.uiInk,
            fontSize: 18,
            height: 1,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          localizedCityName(city, AppLocalizations.of(context)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: context.uiMuted,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            TimeOfDay.fromDateTime(time).format(context),
            maxLines: 1,
            style: TextStyle(
              color: context.uiInk,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _FlightTimeline extends StatelessWidget {
  final String duration;
  final bool direct;
  final int stops;
  final AppLocalizations l10n;

  const _FlightTimeline({
    required this.duration,
    required this.direct,
    required this.stops,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        children: [
          Text(
            duration,
            maxLines: 1,
            style: TextStyle(
              color: context.uiMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _DashedLine()),
              Transform.rotate(
                angle: rtl ? 3.141592653589793 : 0,
                child: Icon(
                  Icons.flight_rounded,
                  size: 14,
                  color: context.uiPrimary,
                ),
              ),
              Expanded(child: _DashedLine()),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            direct ? l10n.flightDirect : l10n.flightStops(stops),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.uiMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedLine extends StatelessWidget {
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _HorizontalDashPainter(context.uiBorder),
        child: const SizedBox(height: 1),
      );
}

class _HorizontalDashPainter extends CustomPainter {
  const _HorizontalDashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 5) {
      canvas.drawLine(
        Offset(x, 0),
        Offset((x + 2.5).clamp(0.0, size.width).toDouble(), 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TicketMetadata extends StatelessWidget {
  final String label;
  final String value;

  const _TicketMetadata({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.uiMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.uiInk,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
}

class _TicketSeparator extends StatelessWidget {
  const _TicketSeparator();

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _VerticalTicketSeparator(
          color: context.uiBorder,
          cutoutColor: Theme.of(context).scaffoldBackgroundColor,
        ),
        child: const SizedBox(width: 12),
      );
}

class _VerticalTicketSeparator extends CustomPainter {
  final Color color;
  final Color cutoutColor;

  const _VerticalTicketSeparator({
    required this.color,
    required this.cutoutColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var y = 0.0; y < size.height; y += 6) {
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(
          size.width / 2,
          (y + 3).clamp(0.0, size.height).toDouble(),
        ),
        line,
      );
    }
    final cutout = Paint()..color = cutoutColor;
    canvas
      ..drawCircle(Offset(size.width / 2, 0), 5, cutout)
      ..drawCircle(Offset(size.width / 2, size.height), 5, cutout);
  }

  @override
  bool shouldRepaint(covariant _VerticalTicketSeparator oldDelegate) =>
      oldDelegate.color != color || oldDelegate.cutoutColor != cutoutColor;
}

class _TicketBarcode extends StatelessWidget {
  const _TicketBarcode();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 54,
        height: 21,
        child: CustomPaint(painter: _BarcodePainter(context.uiInk)),
      );
}

class _BarcodePainter extends CustomPainter {
  const _BarcodePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const pattern = [1, 2, 1, 1, 3, 1, 2, 1, 1, 3, 1, 2, 2, 1, 1, 3, 2, 1];
    final paint = Paint()..color = color;
    var x = 0.0;
    for (var index = 0; index < pattern.length && x < size.width; index++) {
      final width = pattern[index].toDouble();
      canvas.drawRect(Rect.fromLTWH(x, 0, width, size.height), paint);
      x += width + 1;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SampleFlightBadge extends StatelessWidget {
  const _SampleFlightBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: scheme.tertiary.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: scheme.tertiary,
          ),
        ),
      ),
    );
  }
}
