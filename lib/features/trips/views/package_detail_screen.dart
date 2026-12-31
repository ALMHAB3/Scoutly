import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import '../../../core/constants/app_colors.dart';
import '../../../global_widgets/app_network_image.dart';
import '../../../global_widgets/currency_amount_text.dart';
import '../../../l10n/app_localizations.dart';
import '../../../routes/app_routes.dart';
import '../../../models/travel_package_model.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../requests/views/trip_request_screen.dart';
import '../view_models/offer_view_model.dart';
import 'widgets/offer_price.dart';
import 'offer_day_plan_view.dart';

class PackageDetailScreen extends StatefulWidget {
  const PackageDetailScreen(
      {super.key, required this.package, this.create = OfferViewModel.new});

  final TravelPackage package;
  final OfferViewModel Function(TravelPackage package) create;

  @override
  State<PackageDetailScreen> createState() => _PackageDetailScreenState();
}

class _PackageDetailScreenState extends State<PackageDetailScreen> {
  late final _viewModel = widget.create(widget.package);

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  /// Every order for an offer waits for the administrator's decision.
  void _request() {
    if (!_viewModel.isSignedIn) {
      Navigator.of(context).pushNamed(AppRoutes.auth);
      return;
    }
    Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => TripRequestScreen(package: _viewModel.package)));
  }

  Widget _favoriteButton(
          Widget Function(bool saved, VoidCallback toggle) button) =>
      button(
        _viewModel.isFavorite,
        () => _viewModel.toggleFavorite(
            language: Localizations.localeOf(context).languageCode),
      );

  /// Offer content (price, destination info, description, highlights);
  /// the "Offer details" tab of the day-plan view, or the whole page.
  List<Widget> _details(
    BuildContext context,
    AppLocalizations l10n,
    TravelPackage package,
    String languageCode, {
    required bool withBookButton,
  }) =>
      [
        // ── Meta ─────────────────────────────────────────────
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                  color: context.uiTint,
                  borderRadius: BorderRadius.circular(8)),
              child: Text(package.displayLocation(languageCode),
                  style: TextStyle(
                      color: context.uiPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13)),
            ),
            const Spacer(),
            if (package.reviewCount > 0) ...[
              RatingBarIndicator(
                  rating: package.rating,
                  itemSize: 16,
                  itemBuilder: (_, __) =>
                      const Icon(Icons.star_rounded, color: AppColors.amber)),
              const SizedBox(width: 6),
              Text('${package.rating} (${package.reviewCount})',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: context.uiMuted)),
            ],
          ],
        ).animate().fade(duration: 300.ms),
        const SizedBox(height: 20),
        // ── Nights, ticket and hotel ──────────────────────────
        AppCard(
          padding: const EdgeInsets.all(16),
          shadow: false,
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.nights_stay_rounded,
                      color: AppColors.accentTeal, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(l10n.hotelNightsSummary(package.durationNights),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ],
              ),
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1)),
              if (package.flight case final flight?)
                Row(
                  children: [
                    Icon(Icons.flight_takeoff_rounded,
                        color: context.uiPrimary, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${l10n.packageAirline}: ${flight.airline}'
                        '${flight.flightNumber.isEmpty ? '' : ' · ${flight.flightNumber}'}'
                        ' · ${flight.originCode} → ${flight.destinationCode}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                )
              else if (!package.hasPriceBreakdown)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 18, color: context.uiPrimary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.offerWithoutTransport,
                        style: TextStyle(
                          color: context.uiInk,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                )
              else
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    package.flightListingId == null
                        ? l10n.offerWithoutFlight
                        : l10n.flightProviderUnavailable,
                    style: TextStyle(
                      color: context.uiWarning,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (package.hasPriceBreakdown) ...[
                const SizedBox(height: 12),
                if (package.flight != null || package.flightPricePerPerson > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _PriceLine(
                        icon: Icons.flight_rounded,
                        label: l10n.packageTicketPrice,
                        value: package.flight?.economyPrice ??
                            package.flightPricePerPerson),
                  ),
                _PriceLine(
                    icon: Icons.hotel_rounded,
                    label: l10n.packageHotelPricePerNight,
                    value: package.hotelPricePerNight),
              ],
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1)),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                      child: Text(l10n.packageTotalPrice,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 14))),
                  const SizedBox(width: 12),
                  Flexible(child: OfferPrice(offer: package, fontSize: 22)),
                ],
              ),
              if (package.discountPercent > 0)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    l10n.offerDiscount(package.discountPercent),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: context.uiDanger,
                    ),
                  ),
                ),
            ],
          ),
        ).animate().fade(delay: 100.ms).slideY(begin: 0.05, end: 0),
        const SizedBox(height: 16),
        // ── Description ───────────────────────────────────────
        Text(l10n.tripsAboutDestination,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(package.displayDescription(languageCode),
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(height: 1.7))
            .animate()
            .fade(delay: 150.ms),
        const SizedBox(height: 20),
        // ── Highlights ────────────────────────────────────────
        Text(l10n.tripsHighlights,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: package
              .displayHighlights(languageCode)
              .asMap()
              .entries
              .map((e) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color:
                          package.gradient.colors.first.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: package.gradient.colors.first
                              .withValues(alpha: 0.2)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.check_circle_rounded,
                          color: package.gradient.colors.first, size: 14),
                      const SizedBox(width: 6),
                      Text(e.value,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: package.gradient.colors.first)),
                    ]),
                  )
                      .animate(delay: Duration(milliseconds: 80 * e.key))
                      .fade()
                      .scale())
              .toList(),
        ),
        const SizedBox(height: 32),
        if (withBookButton)
          AppButton(
            key: const ValueKey('offer-request'),
            onPressed: _request,
            child: Text(l10n.tripRequestButton),
          ),
        const SizedBox(height: 16),
      ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final package = _viewModel.package;
    final languageCode = Localizations.localeOf(context).languageCode;
    if (package.itinerary.isNotEmpty) {
      return OfferDayPlanView(
        package: package,
        details: _details(context, l10n, package, languageCode,
            withBookButton: false),
        onRequest: _request,
        onRefresh: _viewModel.refresh,
        favoriteButton: _favoriteButton(
          (saved, toggle) => AppIconButton(
            icon:
                saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
            tooltip: package.displayTitle(languageCode),
            color: saved ? AppColors.primary : null,
            onPressed: toggle,
          ),
        ),
      );
    }
    return Scaffold(
      body: ScoutlyRefreshIndicator(
        onRefresh: _viewModel.refresh,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 220,
              pinned: true,
              stretch: true,
              flexibleSpace: FlexibleSpaceBar(
                title: Text(package.displayTitle(languageCode),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.white,
                        shadows: [Shadow(blurRadius: 8)])),
                background: AppNetworkImage(
                  url: package.imageUrl,
                  fallbackIcon: package.icon,
                  fallbackGradient: package.gradient,
                ),
              ),
              actions: [
                _favoriteButton(
                  (saved, toggle) => IconButton(
                    tooltip:
                        saved ? l10n.removeFromFavorites : l10n.addToFavorites,
                    icon: Icon(
                        saved
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        color: AppColors.white),
                    onPressed: toggle,
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  ..._details(context, l10n, package, languageCode,
                      withBookButton: true),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final double value;
  const _PriceLine(
      {required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: context.uiMuted),
        const SizedBox(width: 8),
        Expanded(
            child: Text(label,
                style: TextStyle(fontSize: 13, color: context.uiMuted))),
        CurrencyAmountText(
            amount: value,
            decimalDigits: 0,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
      ],
    );
  }
}
