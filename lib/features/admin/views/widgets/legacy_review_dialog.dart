import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/mvvm/view_model_builder.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';
import '../../view_models/legacy_review_view_model.dart';

/// Decides about the listings of an old attraction partner; pops with the
/// decisions.
class LegacyReviewDialog extends StatelessWidget {
  const LegacyReviewDialog({
    super.key,
    required this.create,
    required this.places,
  });

  final LegacyReviewViewModel Function() create;

  /// The catalog's places a listing can be joined with.
  final List<AttractionModel> places;

  @override
  Widget build(BuildContext context) =>
      ViewModelBuilder(create: create, builder: _dialog);

  Widget _dialog(BuildContext context, LegacyReviewViewModel review) {
    final partner = review.partner;
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final attractionListings =
        partner.listings.where((listing) => listing.canMapToPlace);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 760,
        height: MediaQuery.sizeOf(context).height * .86,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l10n.adminLegacyAttractionReviewTitle}: ${partner.name}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Text(
                l10n.adminLegacyAttractionReviewDescription,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: partner.listings.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(l10n.adminLegacyAttractionNoListings),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (partner.accounts.isNotEmpty) ...[
                          Text(
                            '${l10n.adminPartnerAccounts}: ${partner.accounts.join(', ')}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                        ],
                        for (final listing in partner.listings)
                          Card(
                            color: isDark
                                ? AppColors.darkSurfaceSecondary
                                : context.uiField,
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    listing.title.isEmpty
                                        ? '${l10n.adminPartnerListings} #${listing.id}'
                                        : listing.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    [
                                      listing.type,
                                      [listing.city, listing.country]
                                          .where((part) => part.isNotEmpty)
                                          .join(', '),
                                      listing.active
                                          ? l10n.adminPartnerStatusActive
                                          : l10n.adminPartnerStatusInactive,
                                    ]
                                        .where((part) => part.isNotEmpty)
                                        .join(' • '),
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                  if (listing.description.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      listing.description,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  if (listing.canMapToPlace)
                                    DropdownButtonFormField<String>(
                                      initialValue: review.choice(listing.id),
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        labelText: l10n
                                            .adminLegacyAttractionReviewPlace,
                                        border: const OutlineInputBorder(),
                                      ),
                                      items: [
                                        DropdownMenuItem(
                                          value: LegacyReviewViewModel.omit,
                                          child: Text(
                                              l10n.adminLegacyAttractionOmit),
                                        ),
                                        DropdownMenuItem(
                                          value: LegacyReviewViewModel.create,
                                          child: Text(l10n
                                              .adminLegacyAttractionCreatePlace),
                                        ),
                                        for (final place in places)
                                          DropdownMenuItem(
                                            value:
                                                LegacyReviewViewModel.existing(
                                                    place.id),
                                            child: Text(
                                              '${l10n.adminLegacyAttractionUseExisting}: ${place.title} (${place.location})',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                      ],
                                      onChanged: (value) {
                                        if (value != null) {
                                          review.choose(listing.id, value);
                                        }
                                      },
                                    )
                                  else
                                    Text(
                                      l10n.adminLegacyAttractionNonPlaceListing,
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        if (attractionListings.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(l10n.adminLegacyAttractionNoListings),
                          ),
                      ],
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(l10n.cancel),
                    variant: AppButtonVariant.text,
                  ),
                  const SizedBox(width: 8),
                  AppButton.icon(
                    onPressed: () => Navigator.pop(context, review.decisions),
                    icon: const Icon(Icons.fact_check_outlined),
                    label: Text(l10n.adminLegacyAttractionApproveRetire),
                    expand: false,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
