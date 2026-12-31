import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';
import '../../../../routes/app_routes.dart';
import '../../view_models/attractions_view_model.dart';
import '../attraction_category.dart';
import 'attraction_card.dart';

/// The landmarks that were found, or what to do next when there are none.
class AttractionResults extends StatelessWidget {
  const AttractionResults(
      {super.key,
      required this.viewModel,
      required this.onRefresh,
      required this.onCity});

  final AttractionsViewModel viewModel;

  /// Reads the landmarks again; see [ScoutlyRefreshIndicator].
  final Future<bool> Function() onRefresh;

  /// Searches for a suggested city by its name in the language of the app.
  final ValueChanged<String> onCity;

  static const _emptyPadding = EdgeInsets.fromLTRB(24, 24, 24, 100);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (viewModel.isLoading) {
      return const Center(child: ScoutlyLoadingIndicator());
    }
    return ScoutlyRefreshIndicator(
      onRefresh: onRefresh,
      child: _content(context, l10n),
    );
  }

  Widget _content(BuildContext context, AppLocalizations l10n) {
    if (viewModel.hasError) {
      return PullableState(
        child: AppEmptyState(
          padding: _emptyPadding,
          icon: Icons.wifi_off_rounded,
          title: l10n.attractionCountryLoadError,
          actions: [
            AppButton(
              expand: false,
              onPressed: () => unawaited(viewModel.retry()),
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }
    if (viewModel.results.isEmpty) {
      return PullableState(child: _empty(context, l10n));
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.extentAfter < 400) {
          unawaited(viewModel.loadMore());
        }
        return false;
      },
      child: _grid(viewModel.results),
    );
  }

  Widget _empty(BuildContext context, AppLocalizations l10n) {
    if (!viewModel.cityNotFound && viewModel.selectedCategory != 'all') {
      return AppEmptyState(
        padding: _emptyPadding,
        icon: attractionCategoryIcon(viewModel.selectedCategory),
        title: l10n.attractionNoCategoryTitle,
        actions: [
          AppButton(
            expand: false,
            onPressed: () => viewModel.setCategory('all'),
            child: Text(l10n.attractionShowAllCategories),
          ),
        ],
      );
    }
    final searched = viewModel.hasSearched;
    final language = Localizations.localeOf(context).languageCode;
    return AppEmptyState(
      padding: _emptyPadding,
      icon: searched ? Icons.search_off_rounded : Icons.explore_outlined,
      title: !searched
          ? l10n.attractionExploreTitle
          : viewModel.cityNotFound
              ? l10n.attractionNotFoundTitle
              : l10n.noResults,
      body: searched ? l10n.attractionNotFoundBody : l10n.attractionExploreBody,
      actions: [
        for (final city in AttractionsViewModel.suggestedCities)
          SizedBox(
            height: 48,
            child: Center(
              widthFactor: 1,
              child: AppChip(
                label: AttractionModel.localizedCityName(city, language),
                selected: false,
                icon: Icons.place_outlined,
                onTap: () =>
                    onCity(AttractionModel.localizedCityName(city, language)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _grid(List<AttractionModel> results) => GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260,
            childAspectRatio: 0.78,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12),
        itemCount: results.length + (viewModel.isLoadingMore ? 1 : 0),
        itemBuilder: (context, i) {
          if (i >= results.length) {
            return const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: ScoutlyLoadingIndicator(),
              ),
            );
          }
          return AttractionCard(
            attraction: results[i],
            index: i,
            onTap: () => Navigator.pushNamed(
                context, AppRoutes.attractionDetail,
                arguments: results[i]),
          )
              .animate(delay: Duration(milliseconds: 60 * i))
              .fade()
              .scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1));
        },
      );
}
