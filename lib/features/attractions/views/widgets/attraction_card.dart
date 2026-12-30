import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';
import '../attraction_category.dart';

/// A landmark in the grid of results.
class AttractionCard extends StatelessWidget {
  final AttractionModel attraction;
  final int index;
  final VoidCallback onTap;
  const AttractionCard(
      {super.key,
      required this.attraction,
      required this.index,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final gradient = AppColors
        .destinationGradients[index % AppColors.destinationGradients.length];
    final icon = attractionCategoryIcon(attraction.category);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
                color: gradient.colors.first.withValues(alpha: 0.3),
                blurRadius: 14,
                offset: const Offset(0, 6))
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AppNetworkImage(
                  url: attraction.imageUrl,
                  fallbackIcon: icon,
                  fallbackGradient: gradient),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.overlayLight,
                      AppColors.overlayClear,
                      AppColors.overlayHeavy
                    ],
                    stops: [0, 0.4, 1],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                          color: AppColors.overlayStrong,
                          borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, color: AppColors.white, size: 16),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              attractionCategoryLabel(
                                  l10n, attraction.category),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: AppColors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(attraction.displayName(languageCode),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                  height: 1.25,
                                  color: AppColors.white)),
                          const SizedBox(height: 2),
                          Text(attraction.displayLocation(languageCode),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: AppColors.white.withValues(alpha: 0.9),
                                  fontSize: 13)),
                          const SizedBox(height: 4),
                          if (attraction.rating > 0 &&
                                  attraction.reviewCount > 0 ||
                              !attraction.isExternal)
                            Row(children: [
                              if (attraction.rating > 0 &&
                                  attraction.reviewCount > 0) ...[
                                const Icon(Icons.star_rounded,
                                    color: AppColors.amber, size: 12),
                                Text(
                                  ' ${attraction.rating}',
                                  style: TextStyle(
                                    color:
                                        AppColors.white.withValues(alpha: 0.9),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              const Spacer(),
                              if (!attraction.isExternal)
                                attraction.isFree
                                    ? Text(l10n.free,
                                        style: const TextStyle(
                                            color: AppColors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13))
                                    : attraction.entryFee == null
                                        ? const Text('—',
                                            style: TextStyle(
                                                color: AppColors.white,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15))
                                        : CurrencyAmountText(
                                            amount: attraction.entryFee!,
                                            decimalDigits: 0,
                                            style: const TextStyle(
                                                color: AppColors.white,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15)),
                            ]),
                        ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
