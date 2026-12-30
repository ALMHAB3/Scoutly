import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../trips/views/package_detail_screen.dart';
import '../view_models/offers_view_model.dart';
import 'widgets/travel_offer_card.dart';

/// All offers, opened from the home page.
class PackagesListScreen extends StatelessWidget {
  const PackagesListScreen(
      {super.key, required this.args, this.create = OffersViewModel.new});

  final PackagesListArgs args;
  final OffersViewModel Function(PackagesListArgs args) create;

  String _categoryLabel(AppLocalizations l10n, String c) => switch (c) {
        OffersViewModel.allCategories => l10n.attractionCategoryAll,
        'beach' => l10n.beach,
        'cultural' => l10n.attractionCatCultural,
        'city' => l10n.packageCatCity,
        'mountain' => l10n.packageCatMountain,
        'desert' => l10n.packageCatDesert,
        _ => c,
      };

  @override
  Widget build(BuildContext context) => ViewModelBuilder(
        create: () => create(args)..load(),
        builder: _page,
      );

  Widget _page(BuildContext context, OffersViewModel offers) {
    final l10n = AppLocalizations.of(context);
    final categories = offers.categories;

    return Scaffold(
      appBar: AppBar(
          title: Text(offers.isDeals ? l10n.homeOffers : l10n.homeNewIdeas)),
      body: Column(
        children: [
          if (categories.length > 2)
            SizedBox(
              height: 52,
              child: ListView.separated(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final c = categories[i];
                  return AppChip(
                    label: _categoryLabel(l10n, c),
                    selected: c == offers.category,
                    onTap: () => offers.category = c,
                  );
                },
              ),
            ),
          Expanded(
            child: ScoutlyRefreshIndicator(
              onRefresh: offers.reload,
              child: _buildBody(l10n, offers),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n, OffersViewModel offers) {
    if (offers.isLoading) {
      return const Center(child: ScoutlyLoadingIndicator());
    }
    final visible = offers.visible;
    if (visible.isEmpty) {
      final message = offers.hasFailed
          ? l10n.homeOffersLoadError
          : (offers.isDeals ? l10n.homeNoOffers : l10n.homeNoDestinations);
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          AppEmptyState(
            icon: offers.hasFailed
                ? Icons.cloud_off_rounded
                : Icons.travel_explore_rounded,
            title: message,
            isError: offers.hasFailed,
            actions: [
              AppButton.label(
                text: l10n.retry,
                expand: false,
                onPressed: offers.reload,
              ),
            ],
          ),
        ],
      );
    }
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 440,
        mainAxisExtent: 292,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      itemCount: visible.length,
      itemBuilder: (context, i) => TravelOfferCard(
        package: visible[i],
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => PackageDetailScreen(package: visible[i])),
        ),
      ).animate(delay: Duration(milliseconds: 50 * (i % 8))).fade(),
    );
  }
}
