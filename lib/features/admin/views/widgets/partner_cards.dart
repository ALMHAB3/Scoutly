import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/admin_dashboard_model.dart';
import '../../../../models/legacy_attraction_review_model.dart';

class LegacyAttractionCard extends StatelessWidget {
  final LegacyAttractionPartner partner;
  final bool saving;
  final VoidCallback? onReview;

  const LegacyAttractionCard({
    super.key,
    required this.partner,
    required this.saving,
    required this.onReview,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final statusColor =
        partner.isActive ? AppColors.accentGreen : context.uiMuted;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: context.uiTint,
                  child:
                      Icon(Icons.attractions_rounded, color: context.uiPrimary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    partner.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Chip(
                  label: Text(partner.isActive
                      ? l10n.adminPartnerStatusActive
                      : l10n.adminPartnerStatusInactive),
                  labelStyle: TextStyle(
                    fontFamily:
                        Theme.of(context).textTheme.labelLarge?.fontFamily,
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (partner.accounts.isNotEmpty) ...[
              const SizedBox(height: 8),
              SelectableText(
                partner.accounts.join(', '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _PartnerStat(
                  label: l10n.adminPartnerAccounts,
                  value: partner.accounts.length,
                ),
                _PartnerStat(
                  label: l10n.adminPartnerListings,
                  value: partner.listings.length,
                ),
              ],
            ),
            if (partner.listings.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(l10n.adminLegacyAttractionNoListings),
              )
            else ...[
              const SizedBox(height: 8),
              for (final listing in partner.listings)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    '• ${listing.title.isEmpty ? '#${listing.id}' : listing.title}'
                    ' — ${listing.type}'
                    '${listing.city.isEmpty ? '' : ', ${listing.city}'}'
                    '${listing.country.isEmpty ? '' : ', ${listing.country}'}'
                    ' — ${listing.active ? l10n.adminPartnerStatusActive : l10n.adminPartnerStatusInactive}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
            const Divider(height: 24),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: partner.isReviewed
                  ? Text(
                      l10n.adminLegacyAttractionAccountReviewedBy(
                        partner.reviewedByName?.isNotEmpty == true
                            ? partner.reviewedByName!
                            : l10n.adminDashboard,
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  : AppButton.icon(
                      onPressed: saving ? null : onReview,
                      icon: saving
                          ? const SizedBox.square(
                              dimension: 16,
                              child: ScoutlyLoadingIndicator(),
                            )
                          : const Icon(Icons.fact_check_outlined),
                      label: Text(l10n.adminLegacyAttractionReviewAction),
                      expand: false,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class PartnerCard extends StatelessWidget {
  final AdminPartner partner;
  final String serviceLabel;
  final String statusActionLabel;
  final VoidCallback? onStatusAction;

  const PartnerCard({
    super.key,
    required this.partner,
    required this.serviceLabel,
    required this.statusActionLabel,
    required this.onStatusAction,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final statusColor =
        partner.isActive ? AppColors.accentGreen : context.uiMuted;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: context.uiTint,
                  child: Icon(
                    _serviceIcon(partner.serviceType),
                    color: context.uiPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        partner.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        serviceLabel,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    partner.isActive
                        ? l10n.adminPartnerStatusActive
                        : l10n.adminPartnerStatusInactive,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (partner.contactEmails.isNotEmpty) ...[
              const SizedBox(height: 12),
              SelectableText(
                partner.contactEmails,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _PartnerStat(
                  label: l10n.adminPartnerAccounts,
                  value: partner.accountCount,
                ),
                _PartnerStat(
                  label: l10n.adminPartnerListings,
                  value: partner.listingCount,
                ),
              ],
            ),
            const Divider(height: 24),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: AppButton.icon(
                onPressed: onStatusAction,
                icon: Icon(partner.isActive
                    ? Icons.person_off_outlined
                    : Icons.person_add_alt_1_outlined),
                label: Text(statusActionLabel),
                variant: AppButtonVariant.text,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _serviceIcon(String type) => switch (type) {
        'airline' => Icons.flight_rounded,
        'hotel' => Icons.hotel_rounded,
        'car' => Icons.directions_car_rounded,
        'attraction' => Icons.attractions_rounded,
        'transfer' => Icons.local_taxi_rounded,
        _ => Icons.luggage_rounded,
      };
}

class _PartnerStat extends StatelessWidget {
  final String label;
  final int value;

  const _PartnerStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Chip(
        avatar: const Icon(Icons.insights_outlined, size: 16),
        label: Text('$label: $value'),
        visualDensity: VisualDensity.compact,
      );
}

class PartnerEmptyState extends StatelessWidget {
  final String text;

  const PartnerEmptyState({super.key, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 72),
        child: Column(
          children: [
            Icon(
              Icons.business_outlined,
              size: 44,
              color: context.uiMuted,
            ),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      );
}
