import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/city_names.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_model.dart';
import '../flight_labels.dart';
import 'flight_checkout_widgets.dart';

/// The ticket of one traveler, with its codes.
class FlightTicketCard extends StatelessWidget {
  final FlightModel flight;
  final String reference;
  final List<String> seats;
  final String seatClass;

  /// Null on a per-traveler ticket: the booking total is shown once below.
  final double? totalPrice;
  final String currencyCode;
  final String? passengerName;

  /// Code encoded in this ticket's QR/barcode; defaults to the reference.
  final String? ticketCode;

  const FlightTicketCard({
    super.key,
    required this.flight,
    required this.reference,
    required this.seats,
    required this.seatClass,
    required this.totalPrice,
    required this.currencyCode,
    this.passengerName,
    this.ticketCode,
  });

  String get _code => ticketCode ?? reference;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final localizations = MaterialLocalizations.of(context);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSecondary,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.flight_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        flight.airline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        seatClassLabel(seatClass, l10n).toUpperCase(),
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      TimeOfDay.fromDateTime(flight.departureTime)
                          .format(context),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _TicketFlightLine(
                        duration: flightDuration(flight.durationMinutes, l10n),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      TimeOfDay.fromDateTime(flight.arrivalTime)
                          .format(context),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TicketRoutePoint(
                      code: flight.originCode,
                      city: flight.originCity,
                    ),
                    _TicketRoutePoint(
                      code: flight.destinationCode,
                      city: flight.destinationCity,
                      alignEnd: true,
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Divider(height: 1, color: AppColors.border),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        localizations.formatMediumDate(flight.departureTime),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Flexible(
                      child: _TicketDetail(
                        alignEnd: true,
                        label: l10n.flightAircraft,
                        value: flight.aircraftName,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _TicketDetail(
                        label: l10n.flightPassengerInfo,
                        value: passengerName ?? l10n.flightDemoUser,
                      ),
                    ),
                    Expanded(
                      child: _TicketDetail(
                        label: l10n.flightSelectedSeats,
                        value: seats.isEmpty ? '—' : seats.join(', '),
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _TicketDetail(
                        label: l10n.flightNumber,
                        value: flight.flightNumber,
                      ),
                    ),
                    Expanded(
                      child: _TicketDetail(
                        label: l10n.flightDuration,
                        value: flightDuration(flight.durationMinutes, l10n),
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            height: 26,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final dashCount = (constraints.maxWidth / 9).floor();
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(
                          dashCount,
                          (_) => Container(
                            width: 4,
                            height: 1.2,
                            color: AppColors.border,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Positioned(
                  left: -12,
                  child: _TicketNotch(),
                ),
                Positioned(
                  right: -12,
                  child: _TicketNotch(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 20),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _TicketDetail(
                        label: l10n.flightBookingReferenceLabel,
                        value: reference,
                        valueSize: 17,
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (totalPrice != null) ...[
                      _TicketDetail(
                        label: l10n.flightTotal,
                        value: checkoutMoney(
                          currencyCode,
                          totalPrice!,
                          locale: Localizations.localeOf(context).languageCode,
                        ),
                        valueSize: 17,
                        alignEnd: true,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Semantics(
                      button: true,
                      label: '${l10n.yourTicket}: $_code',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: () => _showTicketQr(context, _code, l10n),
                        child: QrImageView(
                          data: _code,
                          size: 54,
                          padding: EdgeInsets.zero,
                          backgroundColor: AppColors.white,
                          errorCorrectionLevel: QrErrorCorrectLevel.H,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 58,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _BarcodePainter(_code),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _showTicketQr(
    BuildContext context,
    String reference,
    AppLocalizations l10n,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrImageView(
                data: reference,
                size: 240,
                backgroundColor: AppColors.white,
                errorCorrectionLevel: QrErrorCorrectLevel.H,
              ),
              const SizedBox(height: 16),
              Text(
                l10n.flightBookingReferenceLabel,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 4),
              SelectableText(
                reference,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TicketRoutePoint extends StatelessWidget {
  final String code;
  final String city;
  final bool alignEnd;

  const _TicketRoutePoint({
    required this.code,
    required this.city,
    this.alignEnd = false,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment:
            alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            code,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            localizedCityName(city, AppLocalizations.of(context)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      );
}

class _TicketDetail extends StatelessWidget {
  final String label;
  final String value;
  final bool alignEnd;
  final double valueSize;

  const _TicketDetail({
    required this.label,
    required this.value,
    this.alignEnd = false,
    this.valueSize = 13,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment:
            alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: alignEnd ? TextAlign.end : TextAlign.start,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: valueSize,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
}

class _TicketFlightLine extends StatelessWidget {
  final String duration;

  const _TicketFlightLine({required this.duration});

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            duration,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 5),
          // On narrow phones (long localized times) keep only the plane so
          // the ticket never overflows.
          LayoutBuilder(
            builder: (context, constraints) {
              const plane = DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: Icon(
                    Icons.flight_rounded,
                    color: AppColors.white,
                    size: 16,
                  ),
                ),
              );
              if (constraints.maxWidth < 60) {
                return const FittedBox(fit: BoxFit.scaleDown, child: plane);
              }
              return Row(
                children: [
                  const _TicketRouteDot(),
                  Expanded(
                    child: Container(height: 1, color: AppColors.border),
                  ),
                  plane,
                  Expanded(
                    child: Container(height: 1, color: AppColors.border),
                  ),
                  const _TicketRouteDot(),
                ],
              );
            },
          ),
        ],
      );
}

class _TicketRouteDot extends StatelessWidget {
  const _TicketRouteDot();

  @override
  Widget build(BuildContext context) => Container(
        width: 7,
        height: 7,
        decoration: const BoxDecoration(
          color: AppColors.textPrimary,
          shape: BoxShape.circle,
        ),
      );
}

class _TicketNotch extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        width: 24,
        height: 24,
        decoration: const BoxDecoration(
          color: AppColors.darkBackground,
          shape: BoxShape.circle,
        ),
      );
}

class _BarcodePainter extends CustomPainter {
  final String seed;

  const _BarcodePainter(this.seed);

  @override
  void paint(Canvas canvas, Size size) {
    if (seed.isEmpty || size.isEmpty) return;
    final paint = Paint()..color = AppColors.textPrimary;
    // Seeded Random: same bars for the same code on every platform. The old
    // LCG multiply exceeded JavaScript number precision on web and drew a
    // single bar.
    final random = math.Random(seed.hashCode & 0x7fffffff);
    var x = 0.0;
    while (x < size.width) {
      final width = 1.2 + random.nextInt(3).toDouble();
      if (random.nextBool()) {
        canvas.drawRect(
          Rect.fromLTWH(x, 0, width, size.height),
          paint,
        );
      }
      x += width + 1.4;
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter oldDelegate) => oldDelegate.seed != seed;
}
