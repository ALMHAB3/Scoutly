import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../core/constants/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../routes/app_routes.dart';
import '../view_models/my_trips_view_model.dart';
import 'trip_details_screen.dart';
import 'widgets/booking_details_sheet.dart';
import 'widgets/empty_trips.dart';
import 'widgets/trip_item_card.dart';
import 'itinerary_screen.dart';
import '../../requests/views/my_trip_requests_screen.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../global_widgets/app_snackbar.dart';

class MyTripsScreen extends StatefulWidget {
  const MyTripsScreen({super.key, this.create = MyTripsViewModel.new});

  final MyTripsViewModel Function() create;

  @override
  State<MyTripsScreen> createState() => _MyTripsScreenState();
}

class _MyTripsScreenState extends State<MyTripsScreen> {
  late final _viewModel = widget.create();
  bool _loadErrorShown = false;

  @override
  void initState() {
    super.initState();
    _viewModel
      ..addListener(_onTripsChanged)
      ..reload();
  }

  void _onTripsChanged() {
    if (!_viewModel.loadFailed) {
      _loadErrorShown = false;
      return;
    }
    if (_loadErrorShown) return;
    _loadErrorShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppSnackbar.error(context, AppLocalizations.of(context).bookingLoadError);
    });
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(l10n.myTrips,
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  Row(children: [
                    IconButton(
                      onPressed: () {
                        if (!_viewModel.isSignedIn) {
                          Navigator.pushNamed(context, AppRoutes.auth);
                          return;
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MyTripRequestsScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.request_quote_outlined),
                      tooltip: l10n.tripRequestsMine,
                    ),
                    IconButton(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const ItineraryScreen())),
                      icon: const Icon(Icons.route_rounded),
                      tooltip: l10n.itineraryTitle,
                    ),
                    AppButton.icon(
                      onPressed: () =>
                          Navigator.pushNamed(context, AppRoutes.searchFlights),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label:
                          Text(l10n.book, style: const TextStyle(fontSize: 13)),
                      style: ElevatedButton.styleFrom(
                          minimumSize: const Size(80, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 14)),
                    ),
                  ]),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: AppCard(
                key: const ValueKey('my-trips-plan'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                onTap: () => Navigator.pushNamed(context, AppRoutes.planTrip),
                child: Row(
                  children: [
                    Icon(Icons.edit_calendar_rounded, color: context.uiPrimary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.planTripTitle,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(l10n.planTripSubtitle,
                              style: TextStyle(
                                  fontSize: 12, color: context.uiMuted)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: context.uiMuted),
                  ],
                ),
              ),
            ),
            // ── Tabs ───────────────────────────────────────────────────
            ListenableBuilder(
              listenable: _viewModel,
              builder: (_, __) =>
                  _TabBar(trips: _viewModel, l10n: l10n, isDark: isDark),
            ),
            ListenableBuilder(
              listenable: _viewModel,
              builder: (_, __) => _FilterBar(trips: _viewModel, l10n: l10n),
            ),
            // ── Content ────────────────────────────────────────────────
            Expanded(
              child: ListenableBuilder(
                listenable: _viewModel,
                builder: (_, __) {
                  if (_viewModel.isLoading) {
                    return const Center(child: ScoutlyLoadingIndicator());
                  }
                  final items = _viewModel.visibleItems;
                  if (items.isEmpty) {
                    return ScoutlyRefreshIndicator(
                      onRefresh: _viewModel.reload,
                      child: LayoutBuilder(
                        builder: (_, c) => SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: SizedBox(
                            height: c.maxHeight,
                            child: EmptyTrips(
                                l10n: l10n,
                                tab: _viewModel.tab,
                                onShowAll: () =>
                                    _viewModel.filter = TripFilter.all,
                                filtered: _viewModel.filter != TripFilter.all),
                          ),
                        ),
                      ),
                    );
                  }
                  return ScoutlyRefreshIndicator(
                    onRefresh: _viewModel.reload,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final item = items[i];
                        return TripItemCard(
                          item: item,
                          isDark: isDark,
                          l10n: l10n,
                          onTap: () async {
                            final flight = item.flight;
                            if (flight == null) {
                              await showBookingDetailsSheet(context, item);
                              return;
                            }
                            final cancelled = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        TripDetailsScreen(trip: flight)));
                            if (!mounted) return;
                            if (cancelled == true) _viewModel.reload();
                          },
                        )
                            .animate(
                                delay: Duration(milliseconds: 60 * (i % 8)))
                            .fade()
                            .slideY(begin: 0.05, end: 0);
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  final MyTripsViewModel trips;
  final AppLocalizations l10n;
  final bool isDark;
  const _TabBar(
      {required this.trips, required this.l10n, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceSecondary : context.uiField,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: TripTab.values.map((tab) {
          final isSelected = trips.tab == tab;
          final count = trips.countFor(tab);
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => trips.tab = tab,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? AppColors.darkSurface : context.uiSurface)
                      : AppColors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                              color: AppColors.black.withValues(alpha: 0.06),
                              blurRadius: 8)
                        ]
                      : [],
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    count > 0 ? '${tab.label(l10n)} ($count)' : tab.label(l10n),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? context.uiPrimary : context.uiMuted,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  final MyTripsViewModel trips;
  final AppLocalizations l10n;
  const _FilterBar({required this.trips, required this.l10n});

  @override
  Widget build(BuildContext context) {
    final filters = [
      (TripFilter.all, l10n.tripsFilterAll, Icons.apps_rounded),
      (TripFilter.flights, l10n.tripsFilterFlights, Icons.flight_rounded),
      (TripFilter.hotels, l10n.tripsFilterHotels, Icons.hotel_rounded),
      (TripFilter.cars, l10n.tripsFilterCars, Icons.directions_car_rounded),
      (TripFilter.tours, l10n.tripsFilterTours, Icons.local_activity_rounded),
      (
        TripFilter.transfers,
        l10n.tripsFilterTransfers,
        Icons.local_taxi_rounded
      ),
    ];
    return SizedBox(
      height: 52,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (filter, label, icon) = filters[i];
          final selected = trips.filter == filter;
          return AppChip(
            label: label,
            icon: icon,
            selected: selected,
            onTap: () => trips.filter = filter,
          );
        },
      ),
    );
  }
}
