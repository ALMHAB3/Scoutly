import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/app_colors.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/flight_search.dart';
import '../../../routes/app_routes.dart';
import '../view_models/flight_search_view_model.dart';
import 'flight_labels.dart';
import 'widgets/airport_search_sheet.dart';
import 'widgets/flexible_flight_dates_button.dart';
import 'widgets/flight_search_fields.dart';

/// The form that searches flights, starting with [start].
class FlightSearchScreen extends StatefulWidget {
  const FlightSearchScreen({
    super.key,
    this.start = const FlightSearchRouteArgs(),
    this.create = _create,
  });

  final FlightSearchRouteArgs start;
  final FlightSearchViewModel Function(FlightSearchRouteArgs start) create;

  static FlightSearchViewModel _create(FlightSearchRouteArgs start) =>
      FlightSearchViewModel(start: start);

  @override
  State<FlightSearchScreen> createState() => _FlightSearchScreenState();
}

class _FlightSearchScreenState extends State<FlightSearchScreen> {
  late final _viewModel = widget.create(widget.start)..startFromHere();

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _chooseOrigin() async {
    final airport = await showAirportSearch(context);
    if (airport != null) _viewModel.chooseOrigin(airport);
  }

  Future<void> _chooseDestination() async {
    final airport = await showAirportSearch(context);
    if (airport != null) _viewModel.chooseDestination(airport);
  }

  Future<DateTime?> _pickDay(DateTime initial, {DateTime? first}) =>
      showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first ?? DateTime.now(),
        lastDate: DateTime.now().add(const Duration(days: 365)),
      );

  Future<void> _pickDeparture() async {
    final day = await _pickDay(_viewModel.departure);
    if (day != null) _viewModel.setDeparture(day);
  }

  Future<void> _pickReturn() async {
    final departure = _viewModel.departure;
    final day = await _pickDay(
      _viewModel.returnDate ?? departure.add(const Duration(days: 7)),
      first: departure,
    );
    if (day != null) _viewModel.setReturn(day);
  }

  void _search() {
    final l10n = AppLocalizations.of(context);
    final params = _viewModel.search(cityOf: (code) => airportCity(code, l10n));
    if (params == null) {
      AppSnackbar.error(context, l10n.selectDifferentAirports);
      return;
    }
    Navigator.pushNamed(context, AppRoutes.flightResults, arguments: params);
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 60,
            foregroundColor: AppColors.white,
            title: Text(
              l10n.searchFlights,
              style: const TextStyle(
                  color: AppColors.white, fontWeight: FontWeight.w700),
            ),
            flexibleSpace: const FlexibleSpaceBar(
                background: DecoratedBox(
                    decoration:
                        BoxDecoration(gradient: AppColors.primaryGradient))),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Row(
                  children: [
                    FlightTripTypeChip(
                        label: l10n.oneWay,
                        selected: !_viewModel.isRoundTrip,
                        onTap: () => _viewModel.setRoundTrip(false)),
                    const SizedBox(width: 10),
                    FlightTripTypeChip(
                        label: l10n.roundTrip,
                        selected: _viewModel.isRoundTrip,
                        onTap: () => _viewModel.setRoundTrip(true)),
                  ],
                ).animate().fade(duration: 300.ms),
                const SizedBox(height: 20),
                _route(context)
                    .animate()
                    .fade(delay: 100.ms)
                    .slideY(begin: 0.05, end: 0),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FlightDateField(
                        label: l10n.departureDate,
                        date: _viewModel.departure,
                        icon: Icons.flight_takeoff_rounded,
                        l10n: l10n,
                        onTap: _pickDeparture,
                      ),
                    ),
                    if (_viewModel.isRoundTrip) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: FlightDateField(
                          label: l10n.returnDate,
                          date: _viewModel.returnDate,
                          icon: Icons.flight_land_rounded,
                          l10n: l10n,
                          onTap: _pickReturn,
                        ),
                      ),
                    ],
                  ],
                ).animate().fade(delay: 180.ms),
                FlexibleFlightDatesButton(
                  selection: _viewModel.flexible,
                  onChanged: _viewModel.setFlexible,
                ),
                const SizedBox(height: 16),
                AppButton.icon(
                  onPressed: _search,
                  icon: const Icon(Icons.search_rounded),
                  label: Text(l10n.searchFlightsBtn),
                ).animate().fade(delay: 320.ms),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _route(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String cityOf(FlightPlace place) =>
        place.city ?? airportCity(place.code, l10n);
    return AppCard(
      padding: const EdgeInsets.all(4),
      radius: 20,
      child: Column(
        children: [
          FlightAirportField(
            code: _viewModel.origin.code,
            city: cityOf(_viewModel.origin),
            label: l10n.from,
            icon: Icons.flight_takeoff_rounded,
            trailing: _viewModel.isLocating
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: ScoutlyLoadingIndicator(),
                  )
                : null,
            onTap: _chooseOrigin,
          ),
          Divider(
            height: 1,
            indent: 16,
            endIndent: 60,
            color: isDark ? AppColors.darkBorder : context.uiBorder,
          ),
          Stack(
            alignment: AlignmentDirectional.centerEnd,
            children: [
              FlightAirportField(
                code: _viewModel.destination.code,
                city: cityOf(_viewModel.destination),
                label: l10n.to,
                icon: Icons.flight_land_rounded,
                onTap: _chooseDestination,
              ),
              PositionedDirectional(
                end: 12,
                child: IconButton.filled(
                  tooltip: l10n.flightSwapAirports,
                  onPressed: _viewModel.swap,
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.white,
                  ),
                  icon: const Icon(Icons.swap_vert_rounded),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
