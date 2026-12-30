import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/booking/booking_desk.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../core/utils/price_format.dart';
import '../../../global_widgets/app_network_image.dart';
import '../../../global_widgets/app_shell.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/booking_checkout.dart';
import '../../../global_widgets/booking_load_error.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/attraction_model.dart';
import '../../../routes/app_routes.dart';
import '../../nearby/views/places_map_screen.dart';
import '../view_models/attraction_view_model.dart';
import 'attraction_category.dart';
import 'widgets/attraction_details.dart';

/// One landmark, given as the argument of the route.
class AttractionDetailScreen extends StatelessWidget {
  const AttractionDetailScreen(
      {super.key, this.create = AttractionViewModel.new});

  final AttractionViewModel Function(AttractionModel attraction) create;

  Future<void> _book(
      BuildContext context, AttractionViewModel viewModel) async {
    final l10n = AppLocalizations.of(context);
    final result = await viewModel.book(
      language: Localizations.localeOf(context).languageCode,
      confirmedTitle: l10n.notifBookingConfirmedTitle,
      checkout: checkoutFrom(context),
    );
    if (result == null || !context.mounted) return;
    if (result.outcome != BookingOutcome.booked) {
      return showBookingProblem(context, result);
    }
    AppSnackbar.success(context, l10n.attractionTicketBookedSuccess);
    // The new ticket is on the page "My trips".
    AppShellTabController.goToTab(3);
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.home, (_) => false);
  }

  void _openOnMap(BuildContext context, AttractionViewModel viewModel) {
    final place =
        viewModel.onMap(language: Localizations.localeOf(context).languageCode);
    if (place == null) {
      AppSnackbar.info(
          context, AppLocalizations.of(context).attractionLocationUnavailable);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlacesMapScreen(places: [place], selectedPlace: place),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final attraction = ModalRoute.of(context)?.settings.arguments;
    if (attraction is! AttractionModel) return const BookingLoadError();
    return ViewModelBuilder(
      create: () => create(attraction)..recordVisit(),
      builder: _page,
    );
  }

  Widget _page(BuildContext context, AttractionViewModel viewModel) {
    final a = viewModel.attraction;
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final description = a.displayDescription(language);
    final gradientIndex =
        a.id.hashCode.abs() % AppColors.destinationGradients.length;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            stretch: true,
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.white,
            automaticallyImplyLeading: false,
            leading: Navigator.of(context).canPop()
                ? OverlayIconButton(
                    // Mirrors automatically in Arabic (RTL).
                    icon: Icons.arrow_back_rounded,
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                  )
                : null,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(a.displayName(language),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.white,
                      shadows: [Shadow(blurRadius: 8)])),
              background: Stack(
                fit: StackFit.expand,
                children: [
                  AppNetworkImage(
                    url: a.imageUrl,
                    fallbackIcon: attractionCategoryIcon(a.category),
                    fallbackGradient:
                        AppColors.destinationGradients[gradientIndex],
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.overlayLight,
                          AppColors.overlayStrong
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              OverlayIconButton(
                tooltip: viewModel.isFavorite
                    ? l10n.removeFromFavorites
                    : l10n.addToFavorites,
                icon: viewModel.isFavorite
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                onPressed: () => viewModel.toggleFavorite(language: language),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Location + rating
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(children: [
                        const Icon(Icons.place_rounded,
                            color: AppColors.accentPurple, size: 16),
                        const SizedBox(width: 4),
                        Text(a.displayLocation(language),
                            style:
                                TextStyle(color: context.uiMuted, fontSize: 13))
                      ]),
                      if (a.rating > 0 && a.reviewCount > 0)
                        Row(children: [
                          const Icon(Icons.star_rounded,
                              color: AppColors.amber, size: 16),
                          Text('${a.rating} (${a.reviewCount})',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13))
                        ]),
                    ]).animate().fade(duration: 300.ms),
                const SizedBox(height: 16),

                // Tags
                Wrap(spacing: 8, runSpacing: 8, children: [
                  AttractionTag(
                      attractionCategoryLabel(l10n, a.category),
                      attractionCategoryIcon(a.category),
                      AppColors.accentPurple),
                  if (a.isFree)
                    AttractionTag(l10n.free, Icons.money_off_rounded,
                        AppColors.accentGreen),
                  if (a.distanceKm != null)
                    AttractionTag('${a.distanceKm!.toStringAsFixed(1)} km',
                        Icons.near_me_rounded, AppColors.primary),
                ]).animate().fade(delay: 100.ms),
                const SizedBox(height: 20),

                // Description
                if (description.trim().isNotEmpty) ...[
                  Text(l10n.attractionAbout,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(description,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(height: 1.7))
                      .animate()
                      .fade(delay: 150.ms),
                  const SizedBox(height: 20),
                ],
                if (a.imageCredit != null) ...[
                  PhotoCredit(a),
                  const SizedBox(height: 8),
                ],
                if (a.sourceAttribution != null) ...[
                  Text(
                    a.sourceAttribution!,
                    style: TextStyle(
                      color: context.uiMuted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Visiting hours
                if (a.openingHours != null) ...[
                  AttractionInfoCard(
                      title: l10n.attractionVisitingHours,
                      children: [
                        AttractionInfoRow(l10n.openingHours, a.openingHours!),
                        if (a.bestTimeToVisit != null)
                          AttractionInfoRow(l10n.attractionBestTimeToVisit,
                              a.bestTimeToVisit!),
                        AttractionInfoRow(
                            l10n.attractionEntryFee,
                            a.isFree
                                ? l10n.free
                                : a.entryFee == null
                                    ? '—'
                                    : formatPrice(context, a.entryFee!)),
                      ]).animate().fade(delay: 200.ms),
                  const SizedBox(height: 28),
                ],

                // Book ticket
                if (!a.isFree)
                  AppButton.icon(
                    onPressed: viewModel.isBooking
                        ? null
                        : () => _book(context, viewModel),
                    icon: viewModel.isBooking
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child:
                                ScoutlyLoadingIndicator(color: AppColors.white))
                        : const Icon(Icons.confirmation_num_rounded),
                    label: Text(viewModel.isBooking
                        ? l10n.attractionBooking
                        : l10n.attractionBookTicket(a.entryFee == null
                            ? '—'
                            : formatPrice(context, a.entryFee!))),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentPurple),
                  ).animate().fade(delay: 250.ms)
                else
                  AppButton.icon(
                    onPressed: () => _openOnMap(context, viewModel),
                    icon: const Icon(Icons.map_rounded),
                    label: Text(l10n.attractionOpenOnMap),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentGreen),
                  ).animate().fade(delay: 250.ms),
                const SizedBox(height: 20),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
