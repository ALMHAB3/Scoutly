import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/travel_package_model.dart';

/// What an offer costs per person, after the struck-through old price when it
/// is discounted.
class OfferPrice extends StatelessWidget {
  const OfferPrice({
    super.key,
    required this.offer,
    this.color,
    this.fontSize = 17,
  });

  final TravelPackage offer;

  /// Of both prices, for text on a picture.
  final Color? color;
  final double fontSize;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              formatPrice(context, offer.totalPricePerPerson),
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                color: color ?? context.uiPrimary,
              ),
            ),
            if (offer.isDiscounted) ...[
              const SizedBox(width: 8),
              Text(
                formatPrice(context, offer.originalPricePerPerson!),
                semanticsLabel: AppLocalizations.of(context).offerPriceBefore(
                    formatPrice(context, offer.originalPricePerPerson!)),
                style: TextStyle(
                  fontSize: fontSize * .8,
                  color: color ?? context.uiMuted,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: color ?? context.uiMuted,
                ),
              ),
            ],
          ],
        ),
      );
}

class DiscountBadge extends StatelessWidget {
  const DiscountBadge({super.key, required this.offer});

  final TravelPackage offer;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          AppLocalizations.of(context).offerDiscount(offer.discountPercent),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: Color(0xFFB3261E),
          ),
        ),
      );
}
