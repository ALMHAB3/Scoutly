import 'package:flutter/material.dart';

import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/travel_package_model.dart';
import '../../../trips/presentation/widgets/offer_price.dart';

/// Shared package presentation used by the home carousel and the offers list.
/// The photograph introduces the destination; the lower panel makes the
/// included flight/stay and the actual per-person package price explicit.
class TravelOfferCard extends StatelessWidget {
  const TravelOfferCard({
    super.key,
    required this.package,
    required this.onTap,
    this.compact = false,
  });

  final TravelPackage package;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final destination = [
      package.displayLocation(languageCode),
      package.displayCountry(languageCode),
    ]
        .where((part) => part.trim().isNotEmpty)
        .join(languageCode == 'ar' ? '، ' : ', ');

    return Material(
      color: context.uiSurface,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: compact ? 5 : 4,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppNetworkImage(
                    url: package.imageUrl,
                    fallbackIcon: package.icon,
                    fallbackGradient: package.gradient,
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x170E2527),
                          Color(0x000E2527),
                          Color(0x8C0E2527),
                        ],
                        stops: [0, .48, 1],
                      ),
                    ),
                  ),
                  if (package.discountPercent > 0)
                    PositionedDirectional(
                      top: 12,
                      end: 12,
                      child: DiscountBadge(offer: package),
                    ),
                  if (package.isEstimated || package.isFeatured)
                    PositionedDirectional(
                      top: 12,
                      start: 12,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.uiSurface.withValues(alpha: .96),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          child: Text(
                            package.isEstimated
                                ? l10n.offerEstimatedShort
                                : l10n.homeFeaturedOffer,
                            style: TextStyle(
                              color: package.isEstimated
                                  ? context.uiWarning
                                  : context.uiPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    start: 14,
                    end: 14,
                    bottom: 12,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.place_rounded,
                          size: 17,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            destination,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              shadows: [
                                Shadow(
                                  color: Color(0x66000000),
                                  blurRadius: 8,
                                ),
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
            Expanded(
              flex: compact ? 5 : 5,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      package.displayTitle(languageCode),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.uiInk,
                        fontSize: compact ? 17 : 18,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (package.isEstimated)
                      Row(
                        children: [
                          Icon(Icons.route_rounded,
                              size: 16, color: context.uiPrimary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              l10n.offerPlanningSummary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.uiMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          Icon(Icons.flight_takeoff_rounded,
                              size: 16, color: context.uiPrimary),
                          const SizedBox(width: 5),
                          Text(
                            l10n.quickActionFlights,
                            style: TextStyle(
                              color: context.uiMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            child: Container(
                              width: 3,
                              height: 3,
                              decoration: BoxDecoration(
                                color: context.uiMuted,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          Icon(Icons.hotel_rounded,
                              size: 16, color: context.uiPrimary),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              package.durationNights > 0
                                  ? '${l10n.quickActionHotels} · ${l10n.hotelNightsSummary(package.durationNights)}'
                                  : l10n.quickActionHotels,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.uiMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            package.isEstimated
                                ? l10n.offerEstimatedTotalShort
                                : l10n.homeStartingFrom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.uiMuted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        CurrencyAmountText(
                          amount: package.pricePerPerson,
                          suffix: ' ${l10n.perPerson}',
                          decimalDigits: 0,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.uiPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: compact ? 16 : 18,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
