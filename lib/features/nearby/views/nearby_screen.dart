import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../global_widgets/on_return.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../view_models/nearby_view_model.dart';
import 'places_map_screen.dart';
import 'widgets/nearby_categories.dart';
import 'widgets/nearby_errors.dart';
import 'widgets/nearby_place_card.dart';

/// Restaurants, cafés and landmarks around the customer.
class NearbyScreen extends StatefulWidget {
  const NearbyScreen({super.key, this.create = NearbyViewModel.new});

  final NearbyViewModel Function() create;

  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen> {
  late final _viewModel = widget.create();
  final _search = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _viewModel.useLanguage(Localizations.localeOf(context).languageCode);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _search.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _search.clear();
    _viewModel.search('');
  }

  @override
  Widget build(BuildContext context) => OnReturn(
        onReturn: _viewModel.lookAgain,
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (context, _) => Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  _header(context, AppLocalizations.of(context)),
                  Expanded(
                      child: _places(context, AppLocalizations.of(context))),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _header(BuildContext context, AppLocalizations l10n) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(l10n.nearbyTitle,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                IconButton.filledTonal(
                  onPressed: _viewModel.isLoading
                      ? null
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  PlacesMapScreen(places: _viewModel.allPlaces),
                            ),
                          ),
                  icon: const Icon(Icons.map_rounded),
                  tooltip: l10n.placesMapTitle,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _searchField(context, l10n),
            const SizedBox(height: 12),
            NearbyFilterChips(viewModel: _viewModel),
          ],
        ),
      );

  Widget _searchField(BuildContext context, AppLocalizations l10n) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: context.uiField,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.uiBorder),
      ),
      child: TextField(
        controller: _search,
        onChanged: _viewModel.search,
        decoration: InputDecoration(
          hintText: l10n.nearbySearchHint,
          prefixIcon:
              Icon(Icons.search_rounded, color: context.uiMuted, size: 20),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
          suffixIcon: _search.text.isNotEmpty
              ? IconButton(
                  tooltip: l10n.clearSearch,
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  onPressed: _clearSearch,
                )
              : null,
        ),
      ),
    );
  }

  Widget _places(BuildContext context, AppLocalizations l10n) {
    if (_viewModel.isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ScoutlyLoadingIndicator(),
            const SizedBox(height: 14),
            Text(l10n.nearbySearching,
                style: TextStyle(color: context.uiMuted)),
          ],
        ),
      );
    }
    return ScoutlyRefreshIndicator(
      onRefresh: () async {
        await _viewModel.refresh();
        // The page itself says what could not be read.
        return true;
      },
      child: _viewModel.places.isEmpty
          ? PullableState(child: _noPlaces(l10n))
          : _list(),
    );
  }

  Widget _noPlaces(AppLocalizations l10n) {
    if (_viewModel.placesFailed) {
      return NearbyPlacesError(onRetry: _viewModel.reload);
    }
    if (_viewModel.locationError case final error?) {
      return NearbyLocationProblem(error: error);
    }
    return AppEmptyState(
      icon: Icons.place_outlined,
      title: l10n.noNearbyPlaces,
      body: l10n.noNearbyPlacesSubtitle,
      actions: [
        if (_viewModel.filter != NearbyFilter.all)
          AppButton.label(
            text: l10n.viewAll,
            expand: false,
            onPressed: () => _viewModel.setFilter(NearbyFilter.all),
          ),
      ],
    );
  }

  Widget _list() {
    final locationError = _viewModel.locationError;
    final places = _viewModel.places;
    return Column(
      children: [
        if (_viewModel.placesFailed)
          NearbyPlacesError(onRetry: _viewModel.reload, compact: true),
        if (locationError != null)
          NearbyLocationProblem(error: locationError, compact: true),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: places.length,
            itemBuilder: (_, i) => NearbyPlaceCard(
              place: places[i],
              places: _viewModel.allPlaces,
              index: i,
              isSaved: _viewModel.isSaved(places[i]),
              onToggleSaved: () => _viewModel.toggleSaved(places[i]),
            )
                .animate(delay: Duration(milliseconds: 60 * i))
                .fade()
                .slideY(begin: 0.05, end: 0),
          ),
        ),
      ],
    );
  }
}
