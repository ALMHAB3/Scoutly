import 'package:flutter/material.dart';

import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/flight_model.dart';
import '../../../models/flight_search.dart';
import '../../../routes/app_routes.dart';
import '../view_models/flight_results_view_model.dart';
import 'flight_labels.dart';
import 'widgets/flight_date_selector.dart';
import 'widgets/flight_message.dart';
import 'widgets/flight_result_card.dart';
import 'widgets/flight_result_skeleton.dart';
import 'widgets/flight_route_header.dart';

/// The flights found by [search].
class FlightResultsScreen extends StatefulWidget {
  const FlightResultsScreen({
    super.key,
    required this.search,
    this.create = FlightResultsViewModel.new,
  });

  final FlightSearchParams search;
  final FlightResultsViewModel Function(FlightSearchParams search) create;

  @override
  State<FlightResultsScreen> createState() => _FlightResultsScreenState();
}

class _FlightResultsScreenState extends State<FlightResultsScreen> {
  late final _viewModel = widget.create(widget.search);
  bool _isStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isStarted) return;
    _isStarted = true;
    _viewModel.load(
        priceDropTitle: AppLocalizations.of(context).notifPriceDropTitle);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _edit() => Navigator.pushNamed(context, AppRoutes.flightSearch,
      arguments: FlightSearchRouteArgs.of(_viewModel.params));

  void _open(FlightModel flight) =>
      Navigator.pushNamed(context, AppRoutes.flightBooking,
          arguments: (flight: flight, search: _viewModel.params));

  Future<void> _chooseSort() async {
    final sort = await showModalBottomSheet<FlightSort>(
      context: context,
      showDragHandle: true,
      builder: (_) => _SortSheet(chosen: _viewModel.sort),
    );
    if (sort != null && mounted) _viewModel.setSort(sort);
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final flights = _viewModel.flights;
    final params = _viewModel.params;
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      body: SafeArea(
        child: Column(
          children: [
            FlightRouteHeader(
              params: params,
              duration: flights.isEmpty
                  ? null
                  : flightDuration(flights.first.durationMinutes, l10n),
              onFilter: _chooseSort,
              onBack: () => Navigator.of(context).maybePop(),
              l10n: l10n,
            ),
            FlightDateSelector(
              departureDate: params.departureDate,
              returnDate: params.isRoundTrip ? params.returnDate : null,
              // The way back of flexible dates follows the chosen day.
              lastDay: params.isRoundTrip && !params.isFlexible
                  ? params.returnDate
                  : null,
              onSelected: _viewModel.selectDay,
              onReturnSelected: _viewModel.selectReturn,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 13, 20, 9),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  l10n.flightAirlinesCount(_viewModel.airlines),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.uiInk,
                  ),
                ),
              ),
            ),
            if (_viewModel.isPartial)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  l10n.flightProviderWarning,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: context.uiMuted),
                ),
              ),
            Expanded(child: _results(l10n)),
          ],
        ),
      ),
    );
  }

  Widget _results(AppLocalizations l10n) {
    const padding = EdgeInsets.fromLTRB(16, 4, 16, 24);
    if (_viewModel.isLoading) {
      return ListView.builder(
        key: const ValueKey('flight-loading-skeletons'),
        padding: padding,
        itemCount: 3,
        itemBuilder: (_, __) => const FlightResultSkeleton(),
      );
    }
    return ScoutlyRefreshIndicator(
      onRefresh: _viewModel.refresh,
      child: _answer(l10n, padding),
    );
  }

  Widget _answer(AppLocalizations l10n, EdgeInsets padding) {
    if (_viewModel.hasFailed) {
      return FlightMessage(
        icon: Icons.cloud_off_rounded,
        title: l10n.flightProviderUnavailable,
        buttonLabel: l10n.retry,
        onPressed: _viewModel.retry,
        secondaryLabel: l10n.searchFlightsBtn,
        onSecondaryPressed: _edit,
      );
    }
    final flights = _viewModel.flights;
    if (flights.isEmpty) {
      return PullableState(
        child: _NoFlights(params: _viewModel.params, onEdit: _edit),
      );
    }
    return ListView.builder(
      key: const ValueKey('flight-results-list'),
      padding: padding,
      itemCount: flights.length,
      itemBuilder: (context, index) {
        final flight = flights[index];
        return FlightResultCard(
          flight: flight,
          price: _viewModel.pricePerPerson(flight),
          onSelect: _viewModel.isAvailable(flight) ? () => _open(flight) : null,
        );
      },
    );
  }
}

/// Shown when the page is opened without a search.
class FlightSearchMissing extends StatelessWidget {
  const FlightSearchMissing({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.flightSelectTitle)),
      body: FlightMessage(
        icon: Icons.search_rounded,
        title: l10n.searchFlights,
        buttonLabel: l10n.searchFlightsBtn,
        onPressed: () => Navigator.pushNamed(context, AppRoutes.flightSearch),
      ),
    );
  }
}

class _SortSheet extends StatelessWidget {
  const _SortSheet({required this.chosen});

  final FlightSort chosen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget tile(FlightSort sort, IconData icon, String title) => ListTile(
          leading: Icon(icon),
          title: Text(title),
          trailing: sort == chosen
              ? Icon(Icons.check_rounded, color: context.uiPrimary)
              : null,
          onTap: () => Navigator.pop(context, sort),
        );
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          tile(FlightSort.cheapest, Icons.payments_outlined, l10n.cheapest),
          tile(FlightSort.fastest, Icons.schedule_rounded, l10n.fastest),
        ],
      ),
    );
  }
}

class _NoFlights extends StatelessWidget {
  final FlightSearchParams params;
  final VoidCallback onEdit;

  const _NoFlights({
    required this.params,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final dateText = MaterialLocalizations.of(context)
        .formatMediumDate(params.departureDate);
    return AppEmptyState(
      icon: Icons.flight_rounded,
      title: l10n.flightNoResultsForSearch(
        params.originCode,
        params.destinationCode,
        dateText,
      ),
      actions: [
        AppButton.label(
          text: l10n.searchFlightsBtn,
          expand: false,
          onPressed: onEdit,
        ),
      ],
    );
  }
}
