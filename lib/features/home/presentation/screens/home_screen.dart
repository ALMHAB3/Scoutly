import 'package:scoutly/core/utils/city_names.dart';
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../features/flight_booking/logic/flight_controller.dart';
import '../../../../features/flight_booking/logic/flexible_flight_selection.dart';
import '../../../../features/flight_booking/presentation/widgets/flexible_flight_dates_button.dart';
import '../../../../features/notifications/logic/notifications_store.dart';
import '../../../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/current_location_service.dart';
import '../../../../features/attractions/logic/attractions_controller.dart';
import '../../../../features/transfers/presentation/screens/transfers_screen.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';
import '../../../../models/flight_model.dart';
import '../../../../models/travel_package_model.dart';
import '../../../../routes/app_routes.dart';
import '../widgets/scoutly_fact_buddy.dart';
import 'packages_list_screen.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/feature_flags.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../core/tour/app_tour.dart';

class HomeScreen extends StatefulWidget {
  final CurrentLocationService locationService;

  const HomeScreen({
    super.key,
    this.locationService = const CurrentLocationService(),
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _roundTrip = true;
  DateTime _departureDate = DateTime.now().add(const Duration(days: 7));
  DateTime? _returnDate = DateTime.now().add(const Duration(days: 14));
  FlexibleFlightSelection? _flexibleFlightSelection;
  // عدد المسافرين والدرجة بيتختاروا في شاشة Trip Details بعد اختيار الرحلة؛
  // البحث بيتبعت بالقيم الافتراضية اللي الـ API محتاجها (adults=1, economy).
  static const int _passengers = 1;
  static const String _seatClass = 'economy';
  bool _isSearchingFlights = false;
  bool _isLoadingCurrentLocation = false;
  bool _originEdited = false;
  List<AirportOption> _airports = AirportOption.supported;
  List<TravelPackage> _offers = [];
  List<AttractionModel> _monuments = [];
  bool _offersLoading = true;
  bool _monumentsLoading = true;
  bool _offersFailed = false;
  bool _monumentsFailed = false;

  String _fromCode = 'MRA';
  String _fromName = 'Misrata';
  String _toCode = 'MJI';
  String _toName = 'Tripoli';

  @override
  void initState() {
    super.initState();
    _loadAirports();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadHomeSections();
      _loadCurrentAirport();
    });
  }

  /// Pre-fills the origin with the nearest airport when the device can tell
  /// where it is. This runs on its own when Home opens, so a refused
  /// permission, disabled location or a place far from any listed airport
  /// just keeps the default origin instead of greeting the user with an error.
  Future<void> _loadCurrentAirport() async {
    if (_isLoadingCurrentLocation) return;
    setState(() => _isLoadingCurrentLocation = true);
    try {
      final position = await widget.locationService.getPosition();
      final airport = AirportOption.nearestTo(
        position.latitude,
        position.longitude,
      );
      if (!mounted || airport == null || _originEdited) return;
      setState(() {
        _fromCode = airport.code;
        _fromName = airport.city;
      });
    } on CurrentLocationException catch (error) {
      debugPrint('Home origin left as default: ${error.reason}');
    } finally {
      if (mounted) setState(() => _isLoadingCurrentLocation = false);
    }
  }

  Future<void> _loadAirports() async {
    try {
      final airports = await ApiService.instance.searchAirports('');
      if (!mounted || airports.isEmpty) return;
      setState(() => _airports = airports);
    } catch (error) {
      debugPrint(
          'Airport directory unavailable; using built-in airports: $error');
    }
  }

  Future<void> _loadHomeSections() async {
    await Future.wait([_loadOffers(), _loadMonuments()]);
  }

  Future<void> _loadOffers() async {
    try {
      final result = await ApiService.instance.getOffers();
      if (!mounted) return;
      final offers = result.data ?? [];
      offers.sort((a, b) {
        if (a.isFeatured != b.isFeatured) return a.isFeatured ? -1 : 1;
        return a.pricePerPerson.compareTo(b.pricePerPerson);
      });
      setState(() {
        _offers = offers;
        _offersFailed = result.isFailure;
        _offersLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _offersFailed = true;
        _offersLoading = false;
      });
    }
  }

  Future<void> _loadMonuments() async {
    try {
      final destination = _airportByCode(_toCode);
      if (destination == null) {
        if (!mounted) return;
        setState(() {
          _monuments = const [];
          _monumentsLoading = false;
          _monumentsFailed = false;
        });
        return;
      }
      final monuments = await AttractionsController.loadFeaturedMonuments(
        city: destination.city,
        country: destination.country,
        language: Localizations.localeOf(context).languageCode,
        latitude: destination.latitude,
        longitude: destination.longitude,
      );
      if (!mounted) return;
      setState(() {
        _monuments = monuments;
        _monumentsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _monumentsFailed = true;
        _monumentsLoading = false;
      });
    }
  }

  void _swap() {
    setState(() {
      _originEdited = true;
      final c = _fromCode, n = _fromName;
      _fromCode = _toCode;
      _fromName = _toName;
      _toCode = c;
      _toName = n;
    });
  }

  void _setTripType(bool roundTrip) {
    setState(() {
      _roundTrip = roundTrip;
      if (roundTrip && _flexibleFlightSelection != null) {
        _returnDate = _departureDate.add(
          Duration(days: _flexibleFlightSelection!.tripDurationDays),
        );
      } else if (roundTrip && _returnDate == null) {
        _returnDate = _departureDate.add(
          const Duration(days: 7),
        );
      }
    });
  }

  String get _fromCity => _airportByCode(_fromCode)?.city ?? _fromName;

  String get _toCity => _airportByCode(_toCode)?.city ?? _toName;

  AirportOption? _airportByCode(String code) {
    for (final airport in _airports) {
      if (airport.code == code) return airport;
    }
    return AirportOption.byCode(code);
  }

  String _localizedAirportCity(
    String code,
    String fallback,
    AppLocalizations l10n,
  ) {
    final city = switch (code.toUpperCase()) {
      'MJI' => l10n.cityTripoli,
      'MRA' => l10n.cityMisrata,
      'BEN' => l10n.cityBenghazi,
      'SEB' => l10n.citySebha,
      'CAI' => l10n.cityCairo,
      'DXB' => l10n.cityDubai,
      'IST' => l10n.cityIstanbul,
      'JED' => l10n.cityJeddah,
      'DPS' => l10n.cityBali,
      'MLE' => l10n.cityMale,
      'TUN' => l10n.cityTunis,
      'CGK' => l10n.cityJakarta,
      _ => fallback,
    };
    return _localizedCityName(city, l10n);
  }

  String _localizedCityName(String city, AppLocalizations l10n) =>
      localizedCityName(city, l10n);

  Future<void> _chooseAirport({required bool origin}) async {
    final selected = await showModalBottomSheet<AirportOption>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => _AirportPickerSheet(
        airports: _airports,
        onSearch: ApiService.instance.searchAirportDirectory,
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _airports = [
        ..._airports.where((airport) => airport.code != selected.code),
        selected,
      ];
      if (origin) {
        _originEdited = true;
        _fromCode = selected.code;
        _fromName = selected.city;
      } else {
        _toCode = selected.code;
        _toName = selected.city;
        _monuments = [];
        _monumentsLoading = true;
        _monumentsFailed = false;
      }
    });
    if (!origin) _loadMonuments();
  }

  Future<void> _chooseDate({required bool departure}) async {
    final initial =
        departure ? _departureDate : (_returnDate ?? _departureDate);
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: departure ? DateTime.now() : _departureDate,
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _flexibleFlightSelection = null;
      if (departure) {
        _departureDate = selected;
        if (_returnDate != null && _returnDate!.isBefore(selected)) {
          _returnDate = selected.add(const Duration(days: 7));
        }
      } else {
        _returnDate = selected;
      }
    });
  }

  void _setFlexibleFlightSelection(FlexibleFlightSelection? selection) {
    setState(() {
      _flexibleFlightSelection = selection;
      if (selection != null) {
        final firstMonth = selection.departureMonths.reduce(
          (a, b) => a.isBefore(b) ? a : b,
        );
        final now = DateTime.now();
        _departureDate =
            firstMonth.year == now.year && firstMonth.month == now.month
                ? DateTime(now.year, now.month, now.day)
                : firstMonth;
        if (_roundTrip) {
          _returnDate = _departureDate.add(
            Duration(days: selection.tripDurationDays),
          );
        }
      }
    });
  }

  Future<void> _searchFlights() async {
    final l10n = AppLocalizations.of(context);
    if (_fromCode == _toCode) {
      AppSnackbar.error(context, l10n.selectDifferentAirports);
      return;
    }
    final params = FlightSearchParams(
      originCode: _fromCode,
      originCity: _fromCity,
      destinationCode: _toCode,
      destinationCity: _toCity,
      departureDate: _departureDate,
      returnDate: _roundTrip ? _returnDate : null,
      passengers: _passengers,
      seatClass: _seatClass,
      isRoundTrip: _roundTrip,
      flexibleDepartureMonths:
          _flexibleFlightSelection?.departureMonths ?? const [],
      flexibleTripDurationDays: _flexibleFlightSelection?.tripDurationDays ?? 7,
      flexibleWeekendsOnly: _flexibleFlightSelection?.weekendsOnly ?? false,
    );
    setState(() => _isSearchingFlights = true);
    try {
      await Navigator.pushNamed(
        context,
        AppRoutes.flightResults,
        arguments: params,
      );
    } finally {
      if (mounted) setState(() => _isSearchingFlights = false);
    }
  }

  void _openHotels() {
    Navigator.pushNamed(context, AppRoutes.hotelSearch);
  }

  void _openCars() {
    Navigator.pushNamed(context, AppRoutes.carRental);
  }

  void _openTaxi() {
    Navigator.pushNamed(
      context,
      AppRoutes.transfers,
      arguments: TransferSearchRouteArgs(
        initialFromLocation: _fromCity,
        initialToLocation: _toCity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final l10n = AppLocalizations.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Stack(
          children: [
            RefreshIndicator(
              onRefresh: _loadHomeSections,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                  children: [
                    Stack(
                      children: [
                        _Header(topPad: topPad),
                        Padding(
                          padding: EdgeInsets.only(top: topPad + 140),
                          child: _SearchCard(
                            roundTrip: _roundTrip,
                            onTripChanged: _setTripType,
                            fromCode: _fromCode,
                            fromName: _localizedAirportCity(
                              _fromCode,
                              _fromName,
                              l10n,
                            ),
                            toCode: _toCode,
                            toName: _localizedAirportCity(
                              _toCode,
                              _toName,
                              l10n,
                            ),
                            onSwap: _swap,
                            onPickOrigin: () => _chooseAirport(origin: true),
                            onPickDestination: () =>
                                _chooseAirport(origin: false),
                            departureDate: _departureDate,
                            returnDate: _returnDate,
                            flexibleSelection: _flexibleFlightSelection,
                            onPickDepartureDate: () =>
                                _chooseDate(departure: true),
                            onPickReturnDate: () =>
                                _chooseDate(departure: false),
                            onFlexibleDatesChanged: _setFlexibleFlightSelection,
                            isSearching: _isSearchingFlights,
                            onSearch: _searchFlights,
                          ),
                        ),
                      ],
                    ),

                    // ---------- NEW: Rent Car / Taxi / Hotels ----------
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: _ServiceButton(
                              icon: Icons.directions_car_filled_outlined,
                              label: l10n.quickActionCars,
                              onTap: _openCars,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _ServiceButton(
                              icon: Icons.local_taxi_outlined,
                              label: l10n.quickActionTransfers,
                              onTap: taxiServiceEnabled ? _openTaxi : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _ServiceButton(
                              icon: Icons.hotel_outlined,
                              label: l10n.quickActionHotels,
                              onTap: _openHotels,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TourTarget(
                              tourKey: AppTour.visa,
                              title: l10n.tourVisaTitle,
                              body: l10n.tourVisaBody,
                              child: _ServiceButton(
                                icon: Icons.assignment_ind_outlined,
                                label: l10n.quickActionVisa,
                                onTap: () => Navigator.pushNamed(
                                    context, AppRoutes.visa),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // ----------------------------------------------------

                    const SizedBox(height: 24),
                    _HomeSectionHeader(
                      title: l10n.homeMonuments,
                      onViewAll: () =>
                          Navigator.pushNamed(context, AppRoutes.attractions),
                    ),
                    const SizedBox(height: 12),
                    _HomeMonumentsSection(
                      monuments: _monuments,
                      isLoading: _monumentsLoading,
                      hasError: _monumentsFailed,
                      onRetry: _loadMonuments,
                      onTap: (monument) => Navigator.pushNamed(
                        context,
                        AppRoutes.attractionDetail,
                        arguments: monument,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _HomeSectionHeader(
                      title: l10n.homeOffers,
                      onViewAll: () => Navigator.pushNamed(
                        context,
                        AppRoutes.packagesList,
                        arguments: PackagesListArgs(
                          kind: PackagesListKind.deals,
                          packages: _offers,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _HomeOffersSection(
                      offers: _offers,
                      isLoading: _offersLoading,
                      hasError: _offersFailed,
                      onRetry: _loadOffers,
                      onTap: (offer) => Navigator.pushNamed(
                        context,
                        AppRoutes.packageDetail,
                        arguments: offer,
                      ),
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
}

class _HomeSectionHeader extends StatelessWidget {
  const _HomeSectionHeader({required this.title, required this.onViewAll});

  final String title;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.homeText,
              ),
            ),
          ),
          AppButton(
            onPressed: onViewAll,
            child: Text(l10n.viewAll),
            variant: AppButtonVariant.text,
          ),
        ],
      ),
    );
  }
}

class _HomeMonumentsSection extends StatelessWidget {
  const _HomeMonumentsSection({
    required this.monuments,
    required this.isLoading,
    required this.hasError,
    required this.onRetry,
    required this.onTap,
  });

  final List<AttractionModel> monuments;
  final bool isLoading;
  final bool hasError;
  final VoidCallback onRetry;
  final ValueChanged<AttractionModel> onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    if (isLoading) {
      return const SizedBox(
        height: 190,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (monuments.isEmpty) {
      return _HomeSectionMessage(
        message: l10n.homeNoDestinations,
        retryLabel: hasError ? l10n.retry : null,
        onRetry: onRetry,
      );
    }
    return SizedBox(
      height: 210,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: monuments.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final monument = monuments[index];
          return SizedBox(
            width: 220,
            child: Material(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onTap(monument),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppNetworkImage(
                        url: monument.imageUrl,
                        fallbackIcon: Icons.account_balance_rounded,
                        width: double.infinity,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            monument.displayName(languageCode),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.homeText,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            monument.displayLocation(languageCode),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.homeMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HomeOffersSection extends StatelessWidget {
  const _HomeOffersSection({
    required this.offers,
    required this.isLoading,
    required this.hasError,
    required this.onRetry,
    required this.onTap,
  });

  final List<TravelPackage> offers;
  final bool isLoading;
  final bool hasError;
  final VoidCallback onRetry;
  final ValueChanged<TravelPackage> onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final locationSeparator = languageCode == 'ar' ? '، ' : ', ';
    if (isLoading) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (offers.isEmpty) {
      return _HomeSectionMessage(
        message: hasError ? l10n.homeOffersLoadError : l10n.homeNoOffers,
        retryLabel: hasError ? l10n.retry : null,
        onRetry: onRetry,
      );
    }
    return SizedBox(
      height: 240,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: offers.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final offer = offers[index];
          return SizedBox(
            width: 240,
            child: Material(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onTap(offer),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AppNetworkImage(
                            url: offer.imageUrl,
                            fallbackIcon: offer.icon,
                          ),
                          if (offer.isFeatured)
                            Align(
                              alignment: AlignmentDirectional.topStart,
                              child: Container(
                                margin: const EdgeInsets.all(10),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.white.withValues(alpha: 0.94),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  l10n.homeFeaturedOffer,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.homePrimary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            offer.displayTitle(languageCode),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.homeText,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${offer.displayLocation(languageCode)}$locationSeparator${offer.displayCountry(languageCode)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.homeMuted,
                                  ),
                                ),
                              ),
                              CurrencyAmountText(
                                amount: offer.pricePerPerson,
                                prefix: '${l10n.homeStartingFrom} ',
                                decimalDigits: 0,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.homePrimary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HomeSectionMessage extends StatelessWidget {
  const _HomeSectionMessage({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String? retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Center(
        child: Column(
          children: [
            Text(message, textAlign: TextAlign.center),
            if (retryLabel != null)
              AppButton(
                onPressed: onRetry,
                child: Text(retryLabel!),
                variant: AppButtonVariant.text,
              ),
          ],
        ),
      ),
    );
  }
}

// ======================= HEADER =======================

class _Header extends StatelessWidget {
  const _Header({required this.topPad});
  final double topPad;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      height: topPad + 190,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.homePrimary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _DotMapPainter())),
          Positioned(
            left: 20,
            top: topPad + 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.greeting,
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.homeGreeting),
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.homeSearchTitle,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: AppColors.white,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 20,
            top: topPad + 22,
            child: Material(
              color: AppColors.white.withAlpha(50),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NotificationsScreen(),
                    ),
                  );
                },
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: AnimatedBuilder(
                    animation: NotificationsStore.instance,
                    builder: (context, _) {
                      final unread = NotificationsStore.instance.unreadCount;
                      return Semantics(
                        button: true,
                        label: unread > 0
                            ? '${l10n.notificationsTitle}, ${l10n.notifUnreadCount(unread)}'
                            : l10n.notificationsTitle,
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            const Icon(Icons.notifications_none_rounded,
                                color: AppColors.white, size: 22),
                            if (unread > 0)
                              PositionedDirectional(
                                top: 2,
                                end: 2,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 16,
                                    minHeight: 16,
                                  ),
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  decoration: const BoxDecoration(
                                    color: AppColors.homeBadge,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    unread > 9 ? '9+' : '$unread',
                                    style: const TextStyle(
                                      color: AppColors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      height: 1,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DotMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.white.withAlpha(56);
    final blobs = <Rect>[
      Rect.fromCenter(
          center: Offset(size.width * 0.55, size.height * 0.30),
          width: size.width * 0.28,
          height: size.height * 0.24),
      Rect.fromCenter(
          center: Offset(size.width * 0.74, size.height * 0.36),
          width: size.width * 0.32,
          height: size.height * 0.30),
      Rect.fromCenter(
          center: Offset(size.width * 0.88, size.height * 0.58),
          width: size.width * 0.24,
          height: size.height * 0.26),
      Rect.fromCenter(
          center: Offset(size.width * 0.50, size.height * 0.62),
          width: size.width * 0.16,
          height: size.height * 0.20),
    ];
    const step = 9.0;
    for (final b in blobs) {
      for (double x = b.left; x < b.right; x += step) {
        for (double y = b.top; y < b.bottom; y += step) {
          final dx = (x - b.center.dx) / (b.width / 2);
          final dy = (y - b.center.dy) / (b.height / 2);
          if (dx * dx + dy * dy <= 1) {
            canvas.drawCircle(Offset(x, y), 1.8, paint);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ======================= SEARCH CARD =======================

class _SearchCard extends StatelessWidget {
  const _SearchCard({
    required this.roundTrip,
    required this.onTripChanged,
    required this.fromCode,
    required this.fromName,
    required this.toCode,
    required this.toName,
    required this.onSwap,
    required this.onPickOrigin,
    required this.onPickDestination,
    required this.departureDate,
    required this.returnDate,
    required this.flexibleSelection,
    required this.onPickDepartureDate,
    required this.onPickReturnDate,
    required this.onFlexibleDatesChanged,
    required this.isSearching,
    required this.onSearch,
  });

  final bool roundTrip;
  final ValueChanged<bool> onTripChanged;
  final String fromCode, fromName, toCode, toName;
  final VoidCallback onSwap;
  final VoidCallback onPickOrigin, onPickDestination;
  final DateTime departureDate;
  final DateTime? returnDate;
  final FlexibleFlightSelection? flexibleSelection;
  final VoidCallback onPickDepartureDate, onPickReturnDate;
  final ValueChanged<FlexibleFlightSelection?> onFlexibleDatesChanged;
  final bool isSearching;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withAlpha(12),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // One way / Round trip
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.homeToggleBackground,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _TripTab(
                    label: l10n.oneWay,
                    selected: !roundTrip,
                    onTap: () => onTripChanged(false),
                  ),
                ),
                Expanded(
                  child: _TripTab(
                    label: l10n.roundTrip,
                    selected: roundTrip,
                    onTap: () => onTripChanged(true),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // From / To
          Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 54),
                    child: _AirportRow(
                      caption: l10n.from,
                      code: fromCode,
                      name: fromName,
                      filledDot: false,
                      onTap: onPickOrigin,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(28, 8, 54, 8),
                    child: Divider(height: 1, color: AppColors.homeDivider),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 54),
                    child: _AirportRow(
                      caption: l10n.to,
                      code: toCode,
                      name: toName,
                      filledDot: true,
                      onTap: onPickDestination,
                    ),
                  ),
                ],
              ),
              PositionedDirectional(
                end: 0,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Material(
                    color: AppColors.homePrimary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onSwap,
                      child: const SizedBox(
                        width: 42,
                        height: 42,
                        child: Icon(Icons.swap_vert_rounded,
                            color: AppColors.white, size: 22),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Date / Passenger / Class
          Row(
            children: [
              Expanded(
                child: _SelectField(
                  label: l10n.departureDate,
                  icon: Icons.calendar_today_outlined,
                  value: flexibleSelection == null
                      ? MaterialLocalizations.of(context)
                          .formatMediumDate(departureDate)
                      : l10n.flightFlexibleButton,
                  onTap: onPickDepartureDate,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SelectField(
                  label: flexibleSelection != null && roundTrip
                      ? l10n.flightDuration
                      : l10n.returnDate,
                  icon: Icons.calendar_today_outlined,
                  value: flexibleSelection != null && roundTrip
                      ? '${flexibleSelection!.tripDurationDays} ${l10n.flightDays}'
                      : roundTrip && returnDate != null
                          ? MaterialLocalizations.of(context)
                              .formatMediumDate(returnDate!)
                          : '—',
                  onTap: roundTrip ? onPickReturnDate : null,
                ),
              ),
            ],
          ),
          FlexibleFlightDatesButton(
            selection: flexibleSelection,
            onChanged: onFlexibleDatesChanged,
            compact: false,
          ),
          const SizedBox(height: 14),

          // Search Flight
          TourTarget(
            tourKey: AppTour.search,
            title: l10n.tourSearchTitle,
            body: l10n.tourSearchBody,
            radius: 26,
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: AppButton.icon(
                onPressed: isSearching ? null : onSearch,
                icon: isSearching
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.white,
                        ),
                      )
                    : const Icon(Icons.search_rounded, size: 20),
                label: Text(
                  l10n.searchFlightsBtn,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.homePrimary,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TripTab extends StatelessWidget {
  const _TripTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.white : AppColors.transparent,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.homePrimary : AppColors.transparent,
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: selected ? AppColors.homePrimary : AppColors.homeText,
          ),
        ),
      ),
    );
  }
}

class _AirportRow extends StatelessWidget {
  const _AirportRow({
    required this.caption,
    required this.code,
    required this.name,
    required this.filledDot,
    required this.onTap,
  });

  final String caption, code, name;
  final bool filledDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: filledDot ? AppColors.homeText : AppColors.white,
                shape: BoxShape.circle,
                border: filledDot
                    ? null
                    : Border.all(color: AppColors.homePrimary, width: 3),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    caption,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.homeMuted),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        code,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppColors.homeText,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.homeSecondaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AirportPickerSheet extends StatefulWidget {
  const _AirportPickerSheet({
    required this.airports,
    required this.onSearch,
  });

  final List<AirportOption> airports;
  final Future<AirportSearchResult> Function(String query) onSearch;

  @override
  State<_AirportPickerSheet> createState() => _AirportPickerSheetState();
}

class _AirportPickerSheetState extends State<_AirportPickerSheet> {
  final _queryController = TextEditingController();
  late List<AirportOption> _results = widget.airports;
  List<AirportSearchLandmark> _landmarks = const [];
  String _queryType = '';
  bool _isLoading = false;
  int _requestId = 0;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _search(String query) {
    _debounce?.cancel();
    final requestId = ++_requestId;
    final localMatches =
        widget.airports.where((airport) => airport.matches(query)).toList();
    setState(() {
      _results = localMatches;
      _landmarks = const [];
      _queryType = '';
      _isLoading = query.trim().length >= 2;
    });
    if (query.trim().length < 2) return;
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _fetchSearchResults(query, requestId),
    );
  }

  Future<void> _fetchSearchResults(String query, int requestId) async {
    try {
      final result = await widget.onSearch(query);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _results = result.airports;
        _landmarks = result.landmarks;
        _queryType = result.queryType;
      });
    } catch (error) {
      debugPrint(
          'Airport directory search failed; filtering local list: $error');
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _results =
            widget.airports.where((airport) => airport.matches(query)).toList();
        _landmarks = const [];
        _queryType = '';
      });
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _submitQuery(String query) async {
    if (query.trim().length < 2) return;
    _debounce?.cancel();
    final requestId = ++_requestId;
    setState(() => _isLoading = true);
    try {
      final result = await widget.onSearch(query);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _results = result.airports;
        _landmarks = result.landmarks;
        _queryType = result.queryType;
      });
      if (result.airports.length == 1 &&
          const {'airport_code', 'airport_name'}.contains(result.queryType)) {
        Navigator.pop(context, result.airports.single);
      }
    } catch (error) {
      debugPrint('Airport exact selection failed: $error');
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          children: [
            Text(
              l10n.selectAirportTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _queryController,
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: l10n.selectAirportTitle,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: _search,
              onSubmitted: _submitQuery,
            ),
            const SizedBox(height: 8),
            if (_isLoading) const LinearProgressIndicator(),
            Expanded(
              child: _results.isEmpty && _landmarks.isEmpty
                  ? Center(
                      child: Text(
                        _queryType == 'category'
                            ? l10n.airportCategoryAddLocation
                            : l10n.noResults,
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: _landmarks.length + _results.length,
                      itemBuilder: (context, index) {
                        if (index < _landmarks.length) {
                          return _buildLandmarkTile(_landmarks[index], l10n);
                        }
                        final airportIndex = index - _landmarks.length;
                        final airport = _results[airportIndex];
                        final languageCode =
                            Localizations.localeOf(context).languageCode;
                        final cityName = languageCode == 'ar'
                            ? switch (airport.code.toUpperCase()) {
                                'MJI' => l10n.cityTripoli,
                                'MRA' => l10n.cityMisrata,
                                'BEN' => l10n.cityBenghazi,
                                'SEB' => l10n.citySebha,
                                'CAI' => l10n.cityCairo,
                                'DXB' => l10n.cityDubai,
                                'IST' => l10n.cityIstanbul,
                                'JED' => l10n.cityJeddah,
                                'DPS' => l10n.cityBali,
                                'MLE' => l10n.cityMale,
                                'TUN' => l10n.cityTunis,
                                'CGK' => l10n.cityJakarta,
                                _ => airport.city,
                              }
                            : airport.city;
                        final countryName = languageCode == 'ar'
                            ? switch (airport.country.toLowerCase()) {
                                'libya' => l10n.countryLibya,
                                'egypt' => l10n.countryEgypt,
                                'saudi arabia' => l10n.countrySaudiArabia,
                                'turkey' || 'turkiye' => l10n.countryTurkey,
                                'indonesia' => l10n.countryIndonesia,
                                'united arab emirates' ||
                                'uae' =>
                                  l10n.countryUnitedArabEmirates,
                                'maldives' => l10n.countryMaldives,
                                'tunisia' => l10n.countryTunisia,
                                _ => airport.country,
                              }
                            : airport.country;
                        final airportDetails = <String>[
                          airport.airportName,
                          if (airport.icaoCode.isNotEmpty) airport.icaoCode,
                          countryName,
                          airport.isMajor
                              ? l10n.airportMajorLabel
                              : l10n.airportMinorLabel,
                        ].where((part) => part.isNotEmpty).join(' · ');
                        return ListTile(
                          leading: CircleAvatar(
                            child: Icon(
                              airport.isMajor
                                  ? Icons.flight_takeoff_rounded
                                  : Icons.flight_rounded,
                            ),
                          ),
                          title: Text(
                            '$cityName · $countryName [${airport.code}]',
                          ),
                          subtitle: Text(airportDetails),
                          onTap: () => Navigator.pop(context, airport),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLandmarkTile(
    AirportSearchLandmark landmark,
    AppLocalizations l10n,
  ) {
    final languageCode = Localizations.localeOf(context).languageCode;
    final nearest = landmark.nearestAirport;
    final distance = nearest?.distanceKm;
    final nearestLabel = nearest == null
        ? l10n.noResults
        : '${l10n.airportNearestLabel}: ${nearest.code}'
            '${distance == null ? '' : ' · ${distance.toStringAsFixed(0)} km'}';
    final subtitle = <String>[
      _localizedLandmarkCategory(landmark.category, l10n),
      '${landmark.cityAr?.trim().isNotEmpty == true ? landmark.cityAr!.trim() : languageCode == 'ar' ? localizedCityName(landmark.city, l10n) : landmark.city}، ${landmark.countryAr?.trim().isNotEmpty == true ? landmark.countryAr!.trim() : languageCode == 'ar' && landmark.country.toLowerCase() == 'libya' ? l10n.countryLibya : landmark.country}',
      nearestLabel,
      if (landmark.sourceAttribution.isNotEmpty) landmark.sourceAttribution,
      if (landmark.imageSource?.isNotEmpty == true) landmark.imageSource!,
    ].join(' · ');

    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 48,
          height: 48,
          child: landmark.imageUrl == null
              ? const Icon(Icons.place_rounded)
              : CachedNetworkImage(
                  imageUrl: landmark.imageUrl!,
                  fit: BoxFit.cover,
                  placeholder: (context, url) =>
                      const Icon(Icons.image_outlined),
                  errorWidget: (context, url, error) =>
                      const Icon(Icons.place_rounded),
                ),
        ),
      ),
      title: Text(AttractionModel.localizedName(
        landmark.name,
        languageCode,
        arabicName: landmark.nameAr,
      )),
      subtitle: Text(subtitle),
      onTap: nearest == null ? null : () => Navigator.pop(context, nearest),
    );
  }

  String _localizedLandmarkCategory(
    String category,
    AppLocalizations l10n,
  ) =>
      switch (category.toLowerCase()) {
        'museum' => l10n.nearbyCategoryMuseum,
        'activity' || 'activities' => l10n.nearbyCategoryActivity,
        'restaurant' => l10n.nearbyCategoryRestaurant,
        'cafe' || 'café' => l10n.nearbyCategoryCafe,
        'hotel' => l10n.nearbyCategoryHotel,
        'attraction' => l10n.nearbyCategoryAttraction,
        _ => l10n.nearbyCategoryLandmark,
      };
}

class _SelectField extends StatelessWidget {
  const _SelectField({
    required this.label,
    required this.icon,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.homeField,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: AppColors.homeMuted),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(icon, size: 16, color: AppColors.homePrimary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    value,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.homeText,
                    ),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 18, color: AppColors.homeMuted),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ======================= SERVICE BUTTONS (NEW) =======================

class _ServiceButton extends StatefulWidget {
  const _ServiceButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;

  /// Null greys the service out and marks it as coming soon.
  final VoidCallback? onTap;

  @override
  State<_ServiceButton> createState() => _ServiceButtonState();
}

class _ServiceButtonState extends State<_ServiceButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final comingSoon = widget.onTap == null;
    final button = GestureDetector(
      onTapDown: comingSoon ? null : (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppColors.black.withAlpha(12),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.homeTint,
                  shape: BoxShape.circle,
                ),
                child:
                    Icon(widget.icon, size: 22, color: AppColors.homePrimary),
              ),
              const SizedBox(height: 8),
              Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.homeText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!comingSoon) return button;
    return Semantics(
      button: true,
      enabled: false,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          SizedBox(
            width: double.infinity,
            child: ColorFiltered(
              colorFilter: const ColorFilter.matrix(<double>[
                0.2126, 0.7152, 0.0722, 0, 0, //
                0.2126, 0.7152, 0.0722, 0, 0, //
                0.2126, 0.7152, 0.0722, 0, 0, //
                0, 0, 0, 0.5, 0, //
              ]),
              child: button,
            ),
          ),
          PositionedDirectional(
            top: -9,
            child: Container(
              key: const ValueKey('coming-soon-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.homePrimary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                AppLocalizations.of(context).comingSoon,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
