import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/partner_dashboard_model.dart';
import 'partner_panel.dart';
import 'partner_reservation_tile.dart';

class PartnerOverviewView extends StatelessWidget {
  const PartnerOverviewView(
      {super.key, required this.data, required this.isWide});

  final PartnerDashboardData data;
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final columns = isWide ? 4 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${l10n.partnerSubtitle} ${data.companyName}',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 20),
        LayoutBuilder(builder: (context, constraints) {
          final width = (constraints.maxWidth - (columns - 1) * 14) / columns;
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _MetricCard(
                  width: width,
                  title: l10n.partnerListingCount,
                  value: '${data.listingCount}',
                  icon: Icons.inventory_2_outlined,
                  color: AppColors.primary),
              _MetricCard(
                  width: width,
                  title: l10n.partnerActiveListings,
                  value: '${data.activeListingCount}',
                  icon: Icons.check_circle_outline,
                  color: AppColors.accentGreen),
              _MetricCard(
                  width: width,
                  title: l10n.partnerReservationCount,
                  value: '${data.reservationCount}',
                  icon: Icons.book_online_outlined,
                  color: AppColors.accentTeal),
              _MetricCard(
                  width: width,
                  title: l10n.partnerCustomerCount,
                  value: '${data.customerCount}',
                  icon: Icons.people_outline_rounded,
                  color: AppColors.accentOrange),
              _MetricCard(
                  width: width,
                  title: l10n.partnerBookedValue,
                  value: '',
                  amount: data.bookedValue,
                  icon: Icons.payments_outlined,
                  color: AppColors.accentOrange),
            ],
          );
        }),
        const SizedBox(height: 24),
        PartnerHeading(l10n.partnerRecentReservations),
        const SizedBox(height: 12),
        if (data.recentReservations.isEmpty)
          PartnerEmptyPanel(l10n.partnerNoReservations)
        else
          ...data.recentReservations
              .map((item) => PartnerReservationTile(reservation: item)),
      ],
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

  const _MetricCard({
    required this.width,
    required this.title,
    required this.value,
    this.amount,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: PartnerPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: context.uiAccent(color)),
              const SizedBox(height: 14),
              amount == null
                  ? Text(value,
                      style: const TextStyle(
                          fontSize: 25, fontWeight: FontWeight.w800))
                  : CurrencyAmountText(
                      amount: amount!,
                      decimalDigits: 0,
                      style: const TextStyle(
                          fontSize: 25, fontWeight: FontWeight.w800),
                    ),
              const SizedBox(height: 4),
              Text(title,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
      );
}
