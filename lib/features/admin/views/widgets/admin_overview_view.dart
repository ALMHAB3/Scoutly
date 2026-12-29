import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/admin_dashboard_model.dart';
import 'admin_panel.dart';
import 'admin_reservation_tile.dart';
import 'lyd_rate_panel.dart';

/// The figures of the whole business and its latest reservations.
class AdminOverviewView extends StatelessWidget {
  const AdminOverviewView({
    super.key,
    required this.data,
    required this.isWide,
    required this.onShowReservations,
  });

  final AdminDashboardData data;
  final bool isWide;
  final VoidCallback onShowReservations;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cardColumns = isWide ? 3 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.adminSubtitle,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 20),
        LayoutBuilder(builder: (context, constraints) {
          final cardWidth =
              (constraints.maxWidth - (cardColumns - 1) * 14) / cardColumns;
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _MetricCard(
                width: cardWidth,
                title: l10n.adminUserCount,
                value: '${data.totalUserCount}',
                icon: Icons.groups_rounded,
                color: AppColors.primary,
                footnote: l10n.adminCustomerCount,
                footnoteValue: '${data.customerCount}',
              ),
              _MetricCard(
                width: cardWidth,
                title: l10n.adminCustomerCount,
                value: '${data.customerCount}',
                icon: Icons.people_alt_outlined,
                color: AppColors.primary,
                footnote: l10n.adminNewCustomers,
                footnoteValue: '+${data.newCustomers}',
              ),
              _MetricCard(
                width: cardWidth,
                title: l10n.adminPartnerCount,
                value: '${data.partnerCount}',
                icon: Icons.business_outlined,
                color: AppColors.accentPurple,
                footnote: l10n.adminActivePartnerListings,
                footnoteValue: '${data.activePartnerListingCount}',
              ),
              _MetricCard(
                width: cardWidth,
                title: l10n.adminReservationCount,
                value: '${data.reservationCount}',
                icon: Icons.book_online_outlined,
                color: AppColors.accentTeal,
                footnote: l10n.adminFlights,
                footnoteValue: '${data.flightCount}',
              ),
              _MetricCard(
                width: cardWidth,
                title: l10n.adminServices,
                value: '${data.serviceBookingCount}',
                icon: Icons.hotel_outlined,
                color: AppColors.accentOrange,
                footnote: l10n.adminTransfers,
                footnoteValue: '${data.transferCount}',
              ),
              _MetricCard(
                width: cardWidth,
                title: l10n.adminBookedValue,
                value: '',
                amount: data.bookedValue,
                icon: Icons.payments_outlined,
                color: AppColors.accentGreen,
                footnote: l10n.adminReservationCount,
                footnoteValue: '${data.reservationCount}',
              ),
            ],
          );
        }),
        const SizedBox(height: 22),
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _reservationMix(l10n, data)),
              const SizedBox(width: 18),
              Expanded(
                flex: 2,
                child: _recentReservations(l10n, data.recentReservations,
                    compact: true),
              ),
            ],
          )
        else ...[
          _reservationMix(l10n, data),
          const SizedBox(height: 18),
          _recentReservations(l10n, data.recentReservations),
        ],
        const SizedBox(height: 22),
        const LydRatePanel(),
      ],
    );
  }

  Widget _reservationMix(AppLocalizations l10n, AdminDashboardData data) {
    final total =
        data.flightCount + data.serviceBookingCount + data.transferCount;
    return AdminPanel(
      title: l10n.adminReservationBreakdown,
      child: Column(
        children: [
          _MixBar(
            label: l10n.adminFlights,
            count: data.flightCount,
            fraction: total == 0 ? 0 : data.flightCount / total,
            color: AppColors.primary,
          ),
          const SizedBox(height: 18),
          _MixBar(
            label: l10n.adminServices,
            count: data.serviceBookingCount,
            fraction: total == 0 ? 0 : data.serviceBookingCount / total,
            color: AppColors.accentOrange,
          ),
          const SizedBox(height: 18),
          _MixBar(
            label: l10n.adminTransfers,
            count: data.transferCount,
            fraction: total == 0 ? 0 : data.transferCount / total,
            color: AppColors.accentTeal,
          ),
        ],
      ),
    );
  }

  Widget _recentReservations(
      AppLocalizations l10n, List<AdminReservation> reservations,
      {bool compact = false}) {
    return AdminPanel(
      title: l10n.adminRecentReservations,
      trailing: AppButton(
        onPressed: onShowReservations,
        child: Text(l10n.viewAll),
        variant: AppButtonVariant.text,
      ),
      child: reservations.isEmpty
          ? AdminEmptyText(l10n.adminNoReservations)
          : Column(
              children: reservations
                  .take(compact ? 5 : 8)
                  .map((reservation) =>
                      AdminReservationTile(reservation: reservation))
                  .toList(),
            ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final double width;
  final String title;
  final String value;
  final double? amount;
  final IconData icon;
  final Color color;
  final String footnote;
  final String footnoteValue;

  const _MetricCard({
    required this.width,
    required this.title,
    required this.value,
    this.amount,
    required this.icon,
    required this.color,
    required this.footnote,
    required this.footnoteValue,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AppCard(
        padding: const EdgeInsets.all(18),
        radius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: context.uiAccent(color), size: 20),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: amount == null
                  ? Text(
                      value,
                      style: const TextStyle(
                          fontSize: 27, fontWeight: FontWeight.w800),
                    )
                  : CurrencyAmountText(
                      amount: amount!,
                      decimalDigits: 0,
                      style: const TextStyle(
                          fontSize: 27, fontWeight: FontWeight.w800),
                    ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.trending_up_rounded,
                    size: 15, color: context.uiAccent(color)),
                const SizedBox(width: 4),
                Text(
                  footnoteValue,
                  style: TextStyle(
                      color: context.uiAccent(color),
                      fontSize: 12,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    footnote,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MixBar extends StatelessWidget {
  final String label;
  final int count;
  final double fraction;
  final Color color;

  const _MixBar({
    required this.label,
    required this.count,
    required this.fraction,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
            ),
            Text('$count',
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: LinearProgressIndicator(
            value: fraction.clamp(0, 1),
            minHeight: 8,
            backgroundColor: color.withValues(alpha: 0.12),
            color: context.uiAccent(color),
          ),
        ),
      ],
    );
  }
}
