import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/travel_package_proposal.dart';

/// Travel package proposed by Scoutly AI: one row per service, the server
/// total, and Confirm / Change. Same look as the itinerary card.
class PackageCard extends StatelessWidget {
  final TravelPackageProposal proposal;
  final VoidCallback? onConfirm;
  final VoidCallback? onChange;
  final VoidCallback? onRefresh;
  final DateTime Function() clock;

  const PackageCard({
    super.key,
    required this.proposal,
    required this.onConfirm,
    required this.onChange,
    this.onRefresh,
    this.clock = DateTime.now,
  });

  static IconData iconFor(String type) => switch (type) {
        'flight' => Icons.flight_takeoff_rounded,
        'hotel' => Icons.hotel_rounded,
        'car' => Icons.directions_car_rounded,
        _ => Icons.assignment_ind_rounded,
      };

  static String labelFor(AppLocalizations l10n, String type) => switch (type) {
        'flight' => l10n.packageItemFlight,
        'hotel' => l10n.packageItemHotel,
        'car' => l10n.packageItemCar,
        _ => l10n.packageItemVisa,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final expired = proposal.isExpired(clock());
    final muted = AppColors.white.withValues(alpha: 0.85);
    return Container(
      key: ValueKey('package-card-${proposal.packageId}'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        gradient: AppColors.skyGradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.25),
              blurRadius: 18,
              offset: const Offset(0, 8))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                const Icon(Icons.card_travel_rounded,
                    color: AppColors.white, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.packageCardTitle,
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.white)),
                      Text(l10n.packageTravelers(proposal.travelers),
                          style: TextStyle(fontSize: 12, color: muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(color: AppColors.white.withValues(alpha: 0.2), height: 1),
          for (final item in proposal.items)
            Container(
              key: ValueKey('package-item-${item.type}'),
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(iconFor(item.type), color: AppColors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(labelFor(l10n, item.type),
                            style: const TextStyle(
                                color: AppColors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13)),
                        const SizedBox(height: 2),
                        Text(item.summary,
                            style: TextStyle(color: muted, fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    item.price == null
                        ? l10n.packagePriceByPartner
                        : formatPrice(context, item.price!,
                            from: proposal.currency),
                    style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Text(l10n.packageTotal,
                    style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15)),
                const Spacer(),
                Text(
                  formatPrice(context, proposal.total, from: proposal.currency),
                  key: const ValueKey('package-total'),
                  style: const TextStyle(
                      color: AppColors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16),
                ),
              ],
            ),
          ),
          if (expired)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(l10n.packageExpired,
                        key: const ValueKey('package-expired'),
                        style: TextStyle(color: muted, fontSize: 12)),
                  ),
                  AppButton(
                    key: const ValueKey('package-refresh'),
                    onPressed: onRefresh,
                    variant: AppButtonVariant.text,
                    child: Text(l10n.packageRefresh,
                        style: const TextStyle(
                            color: AppColors.white,
                            fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: AppButton(
                    key: const ValueKey('package-change'),
                    onPressed: onChange,
                    variant: AppButtonVariant.secondary,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.white,
                      side: BorderSide(
                          color: AppColors.white.withValues(alpha: 0.5)),
                    ),
                    child: Text(l10n.packageChange,
                        style: const TextStyle(color: AppColors.white)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    key: const ValueKey('package-confirm'),
                    // Expired prices cannot be confirmed.
                    onPressed: expired ? null : onConfirm,
                    variant: AppButtonVariant.secondary,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.white,
                      foregroundColor: AppColors.primary,
                      disabledBackgroundColor:
                          AppColors.white.withValues(alpha: 0.25),
                      disabledForegroundColor:
                          AppColors.white.withValues(alpha: 0.7),
                      side: BorderSide.none,
                    ),
                    child: Text(l10n.packageConfirm,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
