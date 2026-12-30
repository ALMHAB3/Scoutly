import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/transfer_model.dart';
import 'initials.dart';

/// Driver photo, name and rating, the car with its colour, and the plate in
/// a large box, which is what a rider looks for at the curb.
class TaxiDriverCard extends StatelessWidget {
  final TransferModel ride;
  const TaxiDriverCard({super.key, required this.ride});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final company = ride.partnerName ?? ride.providerName;
    final car = [
      if (ride.vehicleColor != null) ride.vehicleColor!,
      ride.vehicleName.isNotEmpty ? ride.vehicleName : ride.vehicleType,
    ].join(' · ');

    if (!ride.hasDriver) {
      return AppCard(
        key: const ValueKey('taxi-driver-pending'),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: context.uiTint,
              child:
                  Icon(Icons.person_search_rounded, color: context.uiPrimary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.taxiDriverPending,
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: context.uiInk),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    l10n.taxiDriverPendingSub(company),
                    style: TextStyle(fontSize: 12.5, color: context.uiMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final name = ride.driverName!.trim();
    return AppCard(
      key: const ValueKey('taxi-driver-card'),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          ClipOval(
            child: SizedBox(
              width: 56,
              height: 56,
              child: ride.driverPhotoUrl != null
                  ? AppNetworkImage(
                      url: ride.driverPhotoUrl,
                      fallbackIcon: Icons.person_rounded,
                      fallbackGradient: AppColors.primaryGradient,
                    )
                  : ColoredBox(
                      color: context.uiTint,
                      child: Center(
                        child: Text(
                          initialsOf(name),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: context.uiPrimary,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: context.uiInk,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (ride.driverRating != null) ...[
                      const Icon(Icons.star_rounded,
                          size: 14, color: AppColors.amber),
                      Text(
                        ' ${ride.driverRating!.toStringAsFixed(1)} · ',
                        style: TextStyle(fontSize: 12, color: context.uiMuted),
                      ),
                    ],
                    Flexible(
                      child: Text(
                        company,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: context.uiMuted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  car,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: context.uiInk,
                  ),
                ),
              ],
            ),
          ),
          if (ride.vehiclePlate != null) ...[
            const SizedBox(width: 10),
            Semantics(
              label: '${l10n.taxiPlateLabel} ${ride.vehiclePlate}',
              child: Container(
                key: const ValueKey('taxi-plate'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: context.uiPageBackground,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: context.uiInk, width: 1.5),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.taxiPlateLabel,
                      style: TextStyle(fontSize: 12, color: context.uiMuted),
                    ),
                    Text(
                      ride.vehiclePlate!,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                        color: context.uiInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
