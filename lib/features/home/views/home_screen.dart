import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/feature_flags.dart';
import '../../../core/tour/app_tour.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/announcement_model.dart';
import '../../../routes/app_routes.dart';
import '../../transfers/views/transfers_screen.dart';
import '../../trips/views/widgets/plan_trip_card.dart';
import '../view_models/flight_card_view_model.dart';
import '../view_models/home_view_model.dart';
import '../view_models/offers_view_model.dart';
import 'widgets/announcement_board.dart';
import 'widgets/flight_card.dart';
import 'widgets/home_header.dart';
import 'widgets/home_sections.dart';
import 'widgets/scoutly_fact_buddy.dart';
import 'widgets/service_button.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.create = HomeViewModel.new,
    this.createFlightCard = FlightCardViewModel.new,
  });

  final HomeViewModel Function() create;
  final FlightCardViewModel Function() createFlightCard;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _home = widget.create();
  late final _flightCard = widget.createFlightCard();

  @override
  void initState() {
    super.initState();
    _flightCard.loadAirports();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _home.load();
      _flightCard.startFromHere();
    });
  }

  @override
  void dispose() {
    _home.dispose();
    _flightCard.dispose();
    super.dispose();
  }

  Future<void> _open(String page, [Object? arguments]) =>
      Navigator.pushNamed(context, page, arguments: arguments);

  Future<void> _openOffers() => _open(
        AppRoutes.packagesList,
        PackagesListArgs(kind: PackagesListKind.deals, packages: _home.offers),
      );

  Future<void> _openAnnouncementTarget(Announcement announcement) async {
    switch (announcement.target) {
      case AnnouncementTarget.offers:
        await _openOffers();
      case AnnouncementTarget.offer:
        final offer = await _home.offerOf(announcement);
        if (!mounted) return;
        await (offer == null
            ? _openOffers()
            : _open(AppRoutes.packageDetail, offer));
      case AnnouncementTarget.hotels:
        await _open(AppRoutes.hotelSearch);
      case AnnouncementTarget.cars:
        await _open(AppRoutes.carRental);
      case AnnouncementTarget.attractions:
        await _open(AppRoutes.attractions);
      case AnnouncementTarget.visa:
        await _open(AppRoutes.visa);
      case AnnouncementTarget.none || AnnouncementTarget.url:
        return;
    }
  }

  Future<void> _searchFlights() async {
    final opened = await _flightCard
        .search((params) => _open(AppRoutes.flightResults, params));
    if (opened || !mounted) return;
    AppSnackbar.error(
        context, AppLocalizations.of(context).selectDifferentAirports);
  }

  void _openTaxi() => _open(
        AppRoutes.transfers,
        TransferSearchRouteArgs(
          initialFromLocation: _flightCard.originCity,
          initialToLocation: _flightCard.destinationCity,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final l10n = AppLocalizations.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Stack(
          children: [
            ScoutlyRefreshIndicator(
              onRefresh: _home.refresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                  children: [
                    Stack(
                      children: [
                        HomeHeader(topPad: topPad),
                        Padding(
                          padding: EdgeInsets.only(top: topPad + 140),
                          child: ListenableBuilder(
                            listenable: _flightCard,
                            builder: (_, __) => FlightCard(
                                card: _flightCard, onSearch: _searchFlights),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: ServiceButton(
                              icon: Icons.directions_car_filled_outlined,
                              label: l10n.quickActionCars,
                              onTap: () => _open(AppRoutes.carRental),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ServiceButton(
                              icon: Icons.local_taxi_outlined,
                              label: l10n.quickActionTransfers,
                              onTap: taxiServiceEnabled ? _openTaxi : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ServiceButton(
                              icon: Icons.hotel_outlined,
                              label: l10n.quickActionHotels,
                              onTap: () => _open(AppRoutes.hotelSearch),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TourTarget(
                              tourKey: AppTour.visa,
                              title: l10n.tourVisaTitle,
                              body: l10n.tourVisaBody,
                              child: ServiceButton(
                                icon: Icons.assignment_ind_outlined,
                                label: l10n.quickActionVisa,
                                onTap: () => _open(AppRoutes.visa),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ListenableBuilder(
                      listenable: _home,
                      builder: (_, __) => _sections(l10n),
                    ),
                  ],
                ),
              ),
            ),
            const Positioned.fill(child: ScoutlyFactBuddy()),
          ],
        ),
      ),
    );
  }

  Widget _sections(AppLocalizations l10n) => Column(
        children: [
          if (_home.announcements.isNotEmpty) ...[
            const SizedBox(height: 24),
            AnnouncementBoard(
              announcements: _home.announcements,
              offers: _home.offers,
              pictureUrl: _home.pictureUrl,
              onOpenTarget: _openAnnouncementTarget,
            ),
          ],
          const SizedBox(height: 24),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: PlanTripCard(),
          ),
          const SizedBox(height: 24),
          HomeSectionHeader(
            title: l10n.homeMonuments,
            onViewAll: () => _open(AppRoutes.attractions),
          ),
          const SizedBox(height: 12),
          HomeMonumentsSection(
            monuments: _home.monuments,
            isLoading: _home.isLoadingMonuments,
            hasError: _home.monumentsFailed,
            onRetry: _home.loadMonuments,
            onTap: (monument) => _open(AppRoutes.attractionDetail, monument),
          ),
          const SizedBox(height: 24),
          HomeSectionHeader(title: l10n.homeOffers, onViewAll: _openOffers),
          const SizedBox(height: 12),
          HomeOffersSection(
            offers: _home.offers,
            isLoading: _home.isLoadingOffers,
            hasError: _home.offersFailed,
            onRetry: _home.loadOffers,
            onTap: (offer) => _open(AppRoutes.packageDetail, offer),
          ),
        ],
      );
}
