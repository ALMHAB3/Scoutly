import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/app_colors.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/hotel_search.dart';
import '../../../routes/app_routes.dart';
import '../view_models/hotel_results_view_model.dart';
import 'hotel_labels.dart';
import 'widgets/hotel_card.dart';

/// Hotels found for the search: price range chips, sort chips and large
/// photo cards (same design as the car rental list). Prices follow the
/// profile currency.
///
/// The [HotelResultsViewModel] of the search page, which closes it, is the
/// argument of the route.
class HotelResultsScreen extends StatefulWidget {
  const HotelResultsScreen({super.key});

  @override
  State<HotelResultsScreen> createState() => _HotelResultsScreenState();
}

class _HotelResultsScreenState extends State<HotelResultsScreen> {
  HotelResultsViewModel? _results;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_results != null) return;
    final results = ModalRoute.of(context)?.settings.arguments;
    if (results is! HotelResultsViewModel) return;
    _results = results;
    final message = results.warnings.isEmpty && results.hasFailed
        ? AppLocalizations.of(context).genericError
        : results.warnings.join(' ').trim();
    if (message.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppSnackbar.warning(context, message);
    });
  }

  void _open(BuildContext context, HotelResultsViewModel results, int index) {
    final HotelChoice choice =
        (hotel: results.hotels[index], params: results.params!);
    Navigator.pushNamed(context, AppRoutes.hotelDetail, arguments: choice);
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    if (results == null) {
      return const Scaffold(body: Center(child: ScoutlyLoadingIndicator()));
    }
    return ListenableBuilder(
      listenable: results,
      builder: (context, _) => _page(context, results),
    );
  }

  Widget _page(BuildContext context, HotelResultsViewModel results) {
    final labels = HotelLabels(AppLocalizations.of(context));
    final params = results.params;
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(
        backgroundColor: context.uiPageBackground,
        surfaceTintColor: AppColors.transparent,
        centerTitle: true,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              labels.resultsTitle(params?.city ?? ''),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: context.uiInk,
              ),
            ),
            if (params != null)
              Text(
                '${labels.dayMonth(params.checkIn)} – '
                '${labels.dayMonth(params.checkOut)} · '
                '${labels.stay(params.nights, params.rooms, params.guests)}',
                style: TextStyle(fontSize: 12, color: context.uiMuted),
              ),
          ],
        ),
      ),
      body: ScoutlyRefreshIndicator(
        onRefresh: results.refresh,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppChipRow(
                      children: [
                        for (final f in HotelFilter.values)
                          AppChip(
                            label: labels.filter(f),
                            selected: results.filter == f,
                            onTap: () => results.setFilter(f),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    AppChipRow(
                      children: [
                        Icon(Icons.sort_rounded,
                            size: 18, color: context.uiMuted),
                        const SizedBox(width: 6),
                        for (final s in HotelSort.values)
                          AppChip(
                            label: labels.sort(s),
                            selected: results.sort == s,
                            soft: true,
                            onTap: () => results.setSort(s),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (results.isLoading)
              const SliverPadding(
                padding: EdgeInsets.only(top: 40),
                sliver: SliverToBoxAdapter(
                  child: Center(child: ScoutlyLoadingIndicator()),
                ),
              )
            else if (results.hotels.isEmpty)
              SliverToBoxAdapter(
                child: AppEmptyState(
                  icon: results.hasFailed
                      ? Icons.cloud_off_rounded
                      : Icons.hotel_rounded,
                  title: results.hasFailed
                      ? labels.searchUnavailable
                      : labels.noResults,
                  isError: results.hasFailed,
                  actions: [
                    if (params != null)
                      AppButton.label(
                        text: labels.tryAgain,
                        expand: false,
                        onPressed: results.retry,
                      ),
                  ],
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                sliver: SliverList.builder(
                  itemCount: results.hotels.length,
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: HotelCard(
                      hotel: results.hotels[i],
                      rooms: params?.rooms ?? 1,
                      labels: labels,
                      onTap: () => _open(context, results, i),
                    )
                        .animate(delay: Duration(milliseconds: 60 * (i % 6)))
                        .fade()
                        .slideY(begin: 0.04, end: 0),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
