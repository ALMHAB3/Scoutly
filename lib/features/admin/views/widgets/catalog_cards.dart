import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';
import '../../../../models/travel_package_model.dart';

class MonumentCard extends StatelessWidget {
  final AttractionModel monument;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const MonumentCard({
    super.key,
    required this.monument,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _CatalogCard(
      title: monument.title,
      subtitle: monument.location,
      imageUrl: monument.imageUrl,
      fallbackIcon: Icons.account_balance_rounded,
      rating: monument.rating,
      reviewCount: monument.reviewCount,
      price: monument.entryFee,
      onEdit: onEdit,
      onDelete: onDelete,
      children: [
        if (monument.categoryLabel.isNotEmpty)
          _CatalogBadge(
              label: monument.categoryLabel, color: AppColors.accentPurple),
        if (monument.workingHours.isNotEmpty)
          _CatalogBadge(
              label: '${l10n.adminWorkingHours}: ${monument.workingHours}',
              color: AppColors.accentTeal),
        if (monument.bestTimeToVisit?.isNotEmpty == true)
          _CatalogBadge(
              label: '${l10n.adminBestTime}: ${monument.bestTimeToVisit}',
              color: AppColors.accentGreen),
        for (final tag in monument.tags.take(4))
          _CatalogBadge(label: tag, color: AppColors.primary),
      ],
    );
  }
}

class OfferCard extends StatelessWidget {
  final TravelPackage offer;
  final VoidCallback onAnnounce;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const OfferCard({
    super.key,
    required this.offer,
    required this.onAnnounce,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    return _CatalogCard(
      title: offer.displayTitle(languageCode),
      subtitle:
          '${offer.displayLocation(languageCode)}${languageCode == 'ar' ? '، ' : ', '}${offer.displayCountry(languageCode)}',
      imageUrl: offer.imageUrl,
      fallbackIcon: offer.icon,
      rating: offer.rating,
      reviewCount: offer.reviewCount,
      price: offer.totalPricePerPerson,
      onAnnounce: onAnnounce,
      announceLabel: offer.announced ?? false
          ? l10n.adminOfferAnnouncement
          : l10n.adminOfferAnnounce,
      onEdit: onEdit,
      onDelete: onDelete,
      children: [
        if (offer.flight != null)
          _CatalogBadge(
            label: '${offer.flight!.airline}'
                '${offer.flight!.flightNumber.isEmpty ? '' : ' · ${offer.flight!.flightNumber}'}'
                ' · ${offer.flight!.originCode} → ${offer.flight!.destinationCode}',
            color: AppColors.primary,
          ),
        if (offer.flight == null)
          _CatalogBadge(
              label: offer.flightListingId == null
                  ? l10n.offerWithoutFlight
                  : l10n.adminOfferFlightMissing,
              color: AppColors.accentOrange),
        if (offer.announced ?? false)
          _CatalogBadge(
              label: l10n.adminOfferOnBoard, color: AppColors.accentTeal),
        if (offer.discountPercent > 0)
          _CatalogBadge(
              label: l10n.offerDiscount(offer.discountPercent),
              color: AppColors.accentRed),
        if (offer.badge.isNotEmpty || offer.isFeatured)
          _CatalogBadge(
              label: offer.badge.isEmpty ||
                      offer.badge.toLowerCase() == 'featured offer' ||
                      offer.badge == 'عرض مميز'
                  ? l10n.homeFeaturedOffer
                  : offer.badge,
              color: AppColors.accentOrange),
        _CatalogBadge(
            label: '${offer.durationNights} ${l10n.adminNights}',
            color: AppColors.accentTeal),
        _CatalogBadge(
            label: l10n.adminCalculatedOfferTotal,
            amount: offer.totalPricePerPerson,
            color: AppColors.accentGreen),
        for (final highlight in offer.highlights.take(4))
          _CatalogBadge(label: highlight, color: AppColors.primary),
      ],
    );
  }
}

class _CatalogCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? imageUrl;
  final IconData fallbackIcon;
  final double rating;
  final int reviewCount;
  final double? price;
  final List<Widget> children;
  final VoidCallback? onAnnounce;
  final String announceLabel;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CatalogCard({
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.fallbackIcon,
    required this.rating,
    required this.reviewCount,
    required this.price,
    required this.children,
    this.onAnnounce,
    this.announceLabel = '',
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      color: isDark ? AppColors.darkSurface : context.uiSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side:
            BorderSide(color: isDark ? AppColors.darkBorder : context.uiBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 76,
                    height: 76,
                    child: AppNetworkImage(
                      url: imageUrl,
                      fallbackIcon: fallbackIcon,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(subtitle,
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.star_rounded,
                              color: AppColors.accentYellow, size: 16),
                          Text('${rating.toStringAsFixed(1)} ($reviewCount)',
                              textDirection: TextDirection.ltr,
                              style: Theme.of(context).textTheme.bodySmall),
                          if (price != null) ...[
                            const Spacer(),
                            CurrencyAmountText(
                                amount: price!,
                                decimalDigits: 0,
                                style: TextStyle(
                                    color: context.uiPrimary,
                                    fontWeight: FontWeight.w800)),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (children.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 7, runSpacing: 7, children: children),
            ],
            const Divider(height: 22),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onAnnounce != null)
                  AppButton.icon(
                    onPressed: onAnnounce,
                    icon: const Icon(Icons.campaign_outlined),
                    label: Text(announceLabel),
                    variant: AppButtonVariant.text,
                  ),
                AppButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: Text(l10n.adminDelete),
                  variant: AppButtonVariant.text,
                ),
                AppButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(l10n.partnerEditListing),
                  variant: AppButtonVariant.secondary,
                  expand: false,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogBadge extends StatelessWidget {
  final String label;
  final Color color;
  final double? amount;

  const _CatalogBadge({
    required this.label,
    required this.color,
    this.amount,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: .22)),
        ),
        child: amount == null
            ? Text(
                label,
                style: TextStyle(
                    color: context.uiAccent(color),
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              )
            : CurrencyAmountText(
                amount: amount!,
                prefix: '$label: ',
                decimalDigits: 0,
                style: TextStyle(
                    color: context.uiAccent(color),
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              ),
      );
}

class CatalogEmpty extends StatelessWidget {
  final String label;
  final IconData icon;

  const CatalogEmpty({super.key, required this.label, required this.icon});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 72),
        child: Column(
          children: [
            Icon(icon, size: 42, color: AppColors.primaryLight),
            const SizedBox(height: 12),
            Text(label, textAlign: TextAlign.center),
          ],
        ),
      );
}
