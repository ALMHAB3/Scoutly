import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';
import '../../../../models/attraction_place_suggestion.dart';
import '../../../../routes/app_routes.dart';
import '../../logic/attractions_controller.dart';
import '../attraction_category.dart';

import 'package:scoutly/global_widgets/scoutly_loading_indicator.dart';
class AttractionsScreen extends StatefulWidget {
  const AttractionsScreen({super.key, this.controller});

  final AttractionsController? controller;

  @override
  State<AttractionsScreen> createState() => _AttractionsScreenState();
}

class _AttractionsScreenState extends State<AttractionsScreen> {
  late final _ctrl = widget.controller ?? AttractionsController();

  /// Cities offered when there is nothing to show yet.
  static const _suggestedCities = [
    'Tripoli',
    'Khoms',
    'Sabratha',
    'Shahhat',
    'Benghazi',
    'Ghadames',
    'Ghat',
    'Misrata',
  ];
  final _searchCtrl = TextEditingController();
  TextEditingController? _autocompleteController;
  FocusNode? _autocompleteFocusNode;
  Timer? _liveSearchTimer;
  String? _suggestionRequestKey;
  Future<List<AttractionPlaceSuggestion>>? _suggestionRequest;
  int _liveSearchGeneration = 0;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    unawaited(_loadDefaultPlace());
  }

  Future<void> _loadDefaultPlace() async {
    final query = await _ctrl.loadDefault(
      language: Localizations.localeOf(context).languageCode,
    );
    if (!mounted || query == null || query.isEmpty) return;
    _setSearchText(query);
  }

  void _setSearchText(String value) {
    _searchCtrl.text = value;
    final controller = _autocompleteController;
    if (controller != null) {
      controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
    if (mounted) setState(() {});
  }

  void _searchCity(String city, String languageCode) {
    final name = AttractionModel.localizedCityName(city, languageCode);
    _setSearchText(name);
    FocusScope.of(context).unfocus();
    unawaited(_ctrl.searchPlace(name, language: languageCode));
  }

  void _clearSearch() {
    _liveSearchTimer?.cancel();
    _liveSearchGeneration++;
    _searchCtrl.clear();
    _autocompleteController?.clear();
    _ctrl.clearSearch();
    _autocompleteFocusNode?.requestFocus();
    if (mounted) setState(() {});
  }

  Future<List<AttractionPlaceSuggestion>> _suggestionsFor(String query) {
    final normalizedQuery = query.trim();
    final language = Localizations.localeOf(context).languageCode;
    final key = '$language:$normalizedQuery';
    if (_suggestionRequestKey != key || _suggestionRequest == null) {
      _suggestionRequestKey = key;
      _suggestionRequest = _ctrl.suggestionsFor(
        normalizedQuery,
        language: language,
      );
    }
    return _suggestionRequest!;
  }

  void _scheduleLiveSearch(String query) {
    _liveSearchTimer?.cancel();
    final generation = ++_liveSearchGeneration;
    final normalizedQuery = query.trim();
    if (normalizedQuery.length < 2) return;

    _liveSearchTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted ||
          generation != _liveSearchGeneration ||
          _autocompleteController?.text.trim() != normalizedQuery) {
        return;
      }
      FocusScope.of(context).unfocus();
      unawaited(_ctrl.searchPlace(
        normalizedQuery,
        language: Localizations.localeOf(context).languageCode,
        suggestionsFuture: _suggestionsFor(normalizedQuery),
      ));
    });
  }

  void _submitSearch() {
    final query = (_autocompleteController?.text ?? _searchCtrl.text).trim();
    if (query.isEmpty) return;
    _liveSearchTimer?.cancel();
    _liveSearchGeneration++;
    FocusScope.of(context).unfocus();
    unawaited(_ctrl.searchPlace(
      query,
      language: Localizations.localeOf(context).languageCode,
      suggestionsFuture: _suggestionRequestKey ==
              '${Localizations.localeOf(context).languageCode}:$query'
          ? _suggestionRequest
          : null,
    ));
  }

  @override
  void dispose() {
    _liveSearchTimer?.cancel();
    if (widget.controller == null) _ctrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.attractionsTitle),
        actions: [
          IconButton(
            key: const ValueKey('attractions-plan'),
            onPressed: () => Navigator.pushNamed(context, AppRoutes.planTrip),
            icon: const Icon(Icons.edit_calendar_rounded),
            tooltip: l10n.planTripTitle,
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Search ──────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(children: [
              Container(
                height: 48,
                decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceSecondary
                        : context.uiField,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : context.uiMuted)),
                child: Autocomplete<AttractionPlaceSuggestion>(
                  displayStringForOption: (suggestion) => suggestion.label,
                  optionsBuilder: (value) => _suggestionsFor(value.text),
                  onSelected: (suggestion) {
                    _liveSearchTimer?.cancel();
                    _liveSearchGeneration++;
                    _setSearchText(suggestion.label);
                    unawaited(_ctrl.loadSuggestion(
                      suggestion,
                      language: Localizations.localeOf(context).languageCode,
                    ));
                  },
                  optionsViewBuilder: (context, onSelected, options) => Align(
                    alignment: AlignmentDirectional.topStart,
                    child: Material(
                      elevation: 5,
                      borderRadius: BorderRadius.circular(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 240),
                        child: ListView(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          children: options.map((suggestion) {
                            final location = [
                              suggestion.city,
                              suggestion.country,
                            ].where((part) => part.isNotEmpty).join(', ');
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.place_outlined),
                              title: Text(suggestion.label),
                              subtitle:
                                  location.isEmpty ? null : Text(location),
                              onTap: () => onSelected(suggestion),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                  fieldViewBuilder: (context, controller, focusNode, _) {
                    _autocompleteController = controller;
                    _autocompleteFocusNode = focusNode;
                    return TextField(
                      controller: controller,
                      focusNode: focusNode,
                      textInputAction: TextInputAction.search,
                      onChanged: (query) {
                        _searchCtrl.text = query;
                        if (query.trim().isEmpty) {
                          _liveSearchTimer?.cancel();
                          _liveSearchGeneration++;
                          _ctrl.clearSearch();
                        } else {
                          _ctrl.invalidatePendingSearch();
                          _scheduleLiveSearch(query);
                        }
                        if (mounted) setState(() {});
                      },
                      onSubmitted: (_) => _submitSearch(),
                      decoration: InputDecoration(
                        hintText: l10n.attractionSearchHint,
                        prefixIcon: IconButton(
                          tooltip: l10n.homeSearchButton,
                          onPressed: _submitSearch,
                          icon: const Icon(Icons.search_rounded,
                              color: AppColors.textSecondary, size: 20),
                        ),
                        suffixIcon: _searchCtrl.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip:
                                    AppLocalizations.of(context).clearSearch,
                                onPressed: _clearSearch,
                                icon: Icon(Icons.close_rounded,
                                    color: context.uiMuted, size: 19),
                              ),
                        border: InputBorder.none,
                        filled: false,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 4),
              ListenableBuilder(
                listenable: _ctrl,
                builder: (_, __) => SizedBox(
                  height: 48,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: AttractionsController.categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final category = AttractionsController.categories[i];
                      // The tap area is taller than the chip that is drawn.
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: () => _ctrl.setCategory(category),
                        child: Center(
                          child: AppChip(
                            label: attractionCategoryLabel(l10n, category),
                            selected: _ctrl.selectedCategory == category,
                            onTap: () => _ctrl.setCategory(category),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ]),
          ),
          // ── Results ───────────────────────────────────────────────────
          Expanded(
            child: ListenableBuilder(
              listenable: _ctrl,
              builder: (_, __) {
                if (_ctrl.isLoading) {
                  return const Center(
                      child: ScoutlyLoadingIndicator());
                }
                if (_ctrl.hasError) {
                  return AppEmptyState(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
                    icon: Icons.wifi_off_rounded,
                    title: l10n.attractionCountryLoadError,
                    actions: [
                      AppButton(
                        expand: false,
                        onPressed: () => unawaited(_ctrl.reload()),
                        child: Text(l10n.retry),
                      ),
                    ],
                  );
                }
                if (_ctrl.results.isEmpty) {
                  if (!_ctrl.cityNotFound && _ctrl.selectedCategory != 'all') {
                    return AppEmptyState(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
                      icon: attractionCategoryIcon(_ctrl.selectedCategory),
                      title: l10n.attractionNoCategoryTitle,
                      actions: [
                        AppButton(
                          expand: false,
                          onPressed: () => _ctrl.setCategory('all'),
                          child: Text(l10n.attractionShowAllCategories),
                        ),
                      ],
                    );
                  }
                  final searched = _ctrl.hasSearched;
                  return AppEmptyState(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
                    icon: searched
                        ? Icons.search_off_rounded
                        : Icons.explore_outlined,
                    title: !searched
                        ? l10n.attractionExploreTitle
                        : _ctrl.cityNotFound
                            ? l10n.attractionNotFoundTitle
                            : l10n.noResults,
                    body: searched
                        ? l10n.attractionNotFoundBody
                        : l10n.attractionExploreBody,
                    actions: [
                      for (final city in _suggestedCities)
                        SizedBox(
                          height: 48,
                          child: Center(
                            widthFactor: 1,
                            child: AppChip(
                              label: AttractionModel.localizedCityName(
                                  city, languageCode),
                              selected: false,
                              icon: Icons.place_outlined,
                              onTap: () => _searchCity(city, languageCode),
                            ),
                          ),
                        ),
                    ],
                  );
                }
                return NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification.metrics.extentAfter < 400 &&
                        _ctrl.hasMore &&
                        !_ctrl.isLoadingMore) {
                      unawaited(_ctrl.loadMore());
                    }
                    return false;
                  },
                  child: GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 260,
                            childAspectRatio: 0.78,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12),
                    itemCount:
                        _ctrl.results.length + (_ctrl.isLoadingMore ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i >= _ctrl.results.length) {
                        return const Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: ScoutlyLoadingIndicator(),
                          ),
                        );
                      }
                      return _AttrCard(
                        attraction: _ctrl.results[i],
                        index: i,
                        onTap: () => Navigator.pushNamed(
                            context, AppRoutes.attractionDetail,
                            arguments: _ctrl.results[i]),
                      )
                          .animate(delay: Duration(milliseconds: 60 * i))
                          .fade()
                          .scale(
                              begin: const Offset(0.95, 0.95),
                              end: const Offset(1, 1));
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// What to do next when there are no landmarks to list.
class _AttrCard extends StatelessWidget {
  final AttractionModel attraction;
  final int index;
  final VoidCallback onTap;
  const _AttrCard(
      {required this.attraction, required this.index, required this.onTap});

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
