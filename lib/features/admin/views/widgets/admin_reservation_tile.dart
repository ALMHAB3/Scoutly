import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/admin_dashboard_model.dart';

class AdminReservationTile extends StatelessWidget {
  final AdminReservation reservation;
  final bool detailed;

  const AdminReservationTile({
    super.key,
    required this.reservation,
    this.detailed = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final date = reservation.reservationDate == null
        ? '—'
        : DateFormat.yMMMd(Localizations.localeOf(context).toString())
            .format(reservation.reservationDate!.toLocal());
    final normalizedStatus = reservation.status.toLowerCase();
    final statusColor = normalizedStatus.contains('cancel')
        ? AppColors.accentRed
        : normalizedStatus.contains('complete') ||
                normalizedStatus.contains('confirm') ||
                normalizedStatus.contains('upcoming')
            ? AppColors.accentGreen
            : AppColors.accentOrange;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: context.uiBorder),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _reservationIcon(reservation.type),
              size: 19,
              color: context.uiPrimary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reservation.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  detailed
                      ? '${reservation.customerName} · ${reservation.type}'
                      : reservation.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (detailed && reservation.customerPhone.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(reservation.customerPhone,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 12)),
                ],
              ],
            ),
          ),
          if (detailed) ...[
            const SizedBox(width: 8),
            Text(date,
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CurrencyAmountText(
                  amount: reservation.amount,
                  decimalDigits: 0,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _statusLabel(l10n, reservation.status),
                  style: TextStyle(
                    fontSize: 12,
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static IconData _reservationIcon(String type) {
    final normalized = type.toLowerCase();
    if (normalized.contains('flight')) return Icons.flight_takeoff_rounded;
    if (normalized.contains('transfer')) return Icons.local_taxi_rounded;
    if (normalized.contains('hotel')) return Icons.hotel_rounded;
    if (normalized.contains('car')) return Icons.directions_car_rounded;
    return Icons.confirmation_num_outlined;
  }

  static String _statusLabel(AppLocalizations l10n, String status) {
    switch (status.toLowerCase()) {
      case 'cancelled':
        return l10n.cancelled;
      case 'completed':
        return l10n.completed;
      case 'upcoming':
      case 'confirmed':
        return status.toLowerCase() == 'upcoming'
            ? l10n.adminUpcoming
            : l10n.adminConfirmed;
      default:
        return status;
    }
  }
}
