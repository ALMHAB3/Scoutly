import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/review_model.dart';
import '../../view_models/hotel_detail_view_model.dart';

/// What guests wrote about a hotel, and the button to write more.
class HotelReviews extends StatelessWidget {
  const HotelReviews(
      {super.key, required this.viewModel, required this.onWrite});

  final HotelDetailViewModel viewModel;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: AppSectionTitle(l10n.hotelGuestReviews)),
            AppButton.icon(
              onPressed: onWrite,
              icon: const Icon(Icons.star_rate_rounded),
              label: Text(l10n.writeAReview),
              variant: AppButtonVariant.text,
            ),
          ],
        ),
        const SizedBox(height: 4),
        _list(context, l10n),
      ],
    );
  }

  Widget _list(BuildContext context, AppLocalizations l10n) {
    if (viewModel.isReadingReviews) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: ScoutlyLoadingIndicator(),
        ),
      );
    }
    final reviews = viewModel.reviews;
    if (reviews == null || reviews.isEmpty) {
      return Text(
        reviews == null ? l10n.genericError : l10n.hotelNoGuestReviews,
        style: TextStyle(color: context.uiMuted),
      );
    }
    return Column(
      children: [
        for (final review in reviews.take(5)) _Review(review),
      ],
    );
  }
}

class _Review extends StatelessWidget {
  const _Review(this.review);

  final ReviewModel review;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
              child: Text(
                review.userName.isEmpty
                    ? '?'
                    : review.userName.substring(0, 1).toUpperCase(),
                style: TextStyle(
                  color: context.uiPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          review.userName.isEmpty
                              ? l10n.reviewAnonymous
                              : review.userName,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: context.uiInk,
                          ),
                        ),
                      ),
                      const Icon(Icons.star_rounded,
                          color: AppColors.accentYellow, size: 16),
                      Text(review.rating.toStringAsFixed(1)),
                    ],
                  ),
                  if (review.comment.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        review.comment,
                        style: TextStyle(
                          fontSize: 13,
                          color: context.uiMuted,
                        ),
                      ),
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
