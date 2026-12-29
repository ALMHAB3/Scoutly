import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/transfer_model.dart';
import 'initials.dart';

/// One ride for the route: who drives, the vehicle and the price.
class TaxiRideOffer extends StatelessWidget {
  final TransferModel ride;
  final int passengers;
  final bool booking;
  final bool enabled;
  final VoidCallback onBook;

  const TaxiRideOffer({
    super.key,
    required this.ride,
    required this.passengers,
    required this.booking,
    required this.enabled,
    required this.onBook,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final who = ride.driverName ?? ride.partnerName ?? ride.providerName;
    final soft =
        context.uiIsDark ? AppColors.darkSurfaceSecondary : context.uiField;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InitialsAvatar(name: who),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      who,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: context.uiInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (ride.driverRating != null) ...[
                          const Icon(Icons.star_rounded,
                              size: 15, color: AppColors.amber),
                          Text(
                            ' ${ride.driverRating!.toStringAsFixed(1)} · ',
                            style:
                                TextStyle(fontSize: 12, color: context.uiMuted),
                          ),
                        ],
                        Flexible(
                          child: Text(
                            ride.driverName != null
                                ? ride.providerName
                                : l10n.transferRidePrivate,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(fontSize: 12, color: context.uiMuted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: soft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 96,
                    height: 60,
                    child: AppNetworkImage(
                      url: ride.vehicleImageUrl,
                      fallbackIcon: switch (ride.vehicleType) {
                        'van' || 'minivan' => Icons.airport_shuttle_rounded,
                        'bus' => Icons.directions_bus_rounded,
                        _ => Icons.local_taxi_rounded,
                      },
                      fallbackGradient: AppColors.destinationGradients[0],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (ride.photoCredit != null && ride.photoLicence != null)
                        Text(
                          'Illustrative photo: ${ride.photoCredit} (${ride.photoLicence})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      if (ride.vehicleType.isNotEmpty)
                        Text(
                          ride.vehicleType.toUpperCase(),
                          style: TextStyle(
                            fontSize: 12,
                            letterSpacing: 1,
                            fontWeight: FontWeight.w700,
                            color: context.uiMuted,
                          ),
                        ),
                      Text(
                        ride.vehicleName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: context.uiInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${ride.maxPassengers == null ? '' : '${l10n.transferUpToPassengers(ride.maxPassengers!)} · '}'
                        '${l10n.carBagsCount(ride.maxLuggage)} · '
                        '${l10n.transferMinutes(ride.durationMinutes)}',
                        maxLines: 2,
                        style: TextStyle(fontSize: 12, color: context.uiMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (ride.includedServices.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final service in ride.includedServices.take(3))
                  AppPill(icon: Icons.check_circle_outline, text: service),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  '${l10n.transferRidePriceNote}\n'
                  '${l10n.transferPassengersCount(passengers)}',
                  style: TextStyle(fontSize: 12, color: context.uiMuted),
                ),
              ),
              CurrencyAmountText(
                amount: ride.priceUSD,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                  color: context.uiPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppButton(
            key: ValueKey('taxi-book-${ride.id}'),
            loading: booking,
            onPressed: enabled ? onBook : null,
            child: Text(l10n.taxiBookFor(formatPrice(context, ride.priceUSD))),
          ),
        ],
      ),
    );
  }
}
