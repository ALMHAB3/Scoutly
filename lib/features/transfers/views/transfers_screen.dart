import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/booking/booking_desk.dart';
import '../../../core/services/current_location_service.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/booking_checkout.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/transfer_model.dart';
import '../view_models/taxi_rides_view_model.dart';
import '../view_models/taxi_route_view_model.dart';
import 'taxi_booking_confirmed_screen.dart';
import 'widgets/taxi_rides_sheet.dart';
import 'widgets/taxi_route_map.dart';
import 'widgets/taxi_route_sheet.dart';
import 'widgets/taxi_route_summary.dart';
import 'widgets/taxi_steps.dart';

class TransferSearchRouteArgs {
  final String initialFromLocation;
  final String initialToLocation;

  const TransferSearchRouteArgs({
    required this.initialFromLocation,
    required this.initialToLocation,
  });
}

/// Taxi booking: 1 Route (map + pickup/destination) → 2 Car (partner rides
/// for the route) → 3 Payment ("How would you like to pay?" when the gateway
/// offers methods, then the payment page) → Booking confirmed.
class TransfersScreen extends StatefulWidget {
  const TransfersScreen({
    super.key,
    this.initialFromLocation,
    this.initialToLocation,
    this.createRoute = TaxiRouteViewModel.new,
    this.createRides = TaxiRidesViewModel.new,
    @visibleForTesting this.showMapTiles = true,
  });

  final String? initialFromLocation;
  final String? initialToLocation;
  final TaxiRouteViewModel Function({String? from, String? to}) createRoute;
  final TaxiRidesViewModel Function() createRides;

  /// Tests turn the map tiles off (no network).
  final bool showMapTiles;

  @override
  State<TransfersScreen> createState() => _TransfersScreenState();
}

class _TransfersScreenState extends State<TransfersScreen> {
  late final _route = widget.createRoute(
      from: widget.initialFromLocation, to: widget.initialToLocation);
  late final _rides = widget.createRides();
  late final _from = TextEditingController(text: _route.pickup.text);
  late final _to = TextEditingController(text: _route.destination.text);
  final _map = MapController();
  bool _mapReady = false;
  (LatLng?, LatLng?)? _shownStops;

  AppLocalizations get _l10n => AppLocalizations.of(context);

  @override
  void initState() {
    super.initState();
    _route.addListener(_followRoute);
    if (_route.pickup.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _useMyLocation());
    }
  }

  @override
  void dispose() {
    _route.dispose();
    _rides.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  /// The fields and the map show what the view model decided.
  void _followRoute() {
    for (final (field, place) in [
      (_from, _route.pickup),
      (_to, _route.destination),
    ]) {
      if (field.text != place.text) field.text = place.text;
    }
    final stops = (_route.pickup.point, _route.destination.point);
    if (stops != _shownStops) _fitRoute();
  }

  void _fitRoute() {
    if (!_mapReady) return;
    final (from, to) =
        _shownStops = (_route.pickup.point, _route.destination.point);
    if (from != null && to != null && from != to) {
      _map.fitCamera(CameraFit.coordinates(
        coordinates: [from, to],
        padding: const EdgeInsets.fromLTRB(60, 130, 60, 430),
        maxZoom: 16,
      ));
    } else if ((from ?? to) case final only?) {
      _map.move(only, 15);
    }
  }

  Future<void> _useMyLocation() async {
    final problem = await _route.useMyLocation();
    if (problem == null || !mounted) return;
    AppSnackbar.error(
      context,
      switch (problem) {
        CurrentLocationError.serviceDisabled =>
          _l10n.taxiLocationServiceDisabled,
        CurrentLocationError.permissionDenied =>
          _l10n.taxiLocationPermissionDenied,
        CurrentLocationError.permissionDeniedForever =>
          _l10n.taxiLocationPermissionDeniedForever,
        CurrentLocationError.unableToDetermine => _l10n.taxiLocationUnavailable,
      },
    );
  }

  Future<void> _pickTime() async {
    final current = _route.pickupTime;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
          context: context,
          initialTime: TimeOfDay.fromDateTime(current),
        ) ??
        TimeOfDay.fromDateTime(current);
    if (!mounted) return;
    _route.setPickupTime(
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _findRides() async {
    final route = _route.route;
    if (route == null) {
      AppSnackbar.error(context, _l10n.transferLocationRequired);
      return;
    }
    await _rides.search(
      route,
      waiting: savingOverlay(
        context,
        title: _l10n.quickActionTransfers,
        subtitle: '${route.from}  →  ${route.to}',
      ),
    );
  }

  Future<void> _book(TransferModel ride) async {
    final l10n = _l10n;
    final km = _route.distanceKm;
    final minutes = _route.driveMinutes;
    final result = await _rides.book(
      ride,
      checkout: checkoutFrom(
        context,
        header: const TaxiSteps(current: 2),
        summary: TaxiRouteSummary(
          from: ride.pickupLocation,
          to: ride.dropoffLocation,
          distance:
              km == null ? null : l10n.taxiDistanceKm(km.toStringAsFixed(1)),
          duration: minutes == null ? null : taxiDriveTime(l10n, minutes),
        ),
      ),
      saving: savingOverlay(
        context,
        title: l10n.transferBookedSuccess,
        subtitle: '${ride.pickupLocation} → ${ride.dropoffLocation}',
      ),
    );
    if (result == null || !mounted) return;
    if (result.outcome != BookingOutcome.booked) {
      return showBookingProblem(context, result,
          taken: l10n.transferScheduleConflict);
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => TaxiBookingConfirmedScreen(
          ride: ride,
          reference: result.reference,
          passengers: _rides.passengers,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([_route, _rides]),
        builder: (context, _) => PopScope(
          canPop: !_rides.isShown,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _rides.hide();
          },
          child: Scaffold(
            backgroundColor: context.uiPageBackground,
            resizeToAvoidBottomInset: true,
            body: Stack(
              children: [
                TaxiRouteMap(
                  map: _map,
                  from: _route.pickup.point,
                  to: _route.destination.point,
                  showTiles: widget.showMapTiles,
                  onReady: () {
                    _mapReady = true;
                    _fitRoute();
                  },
                  onTap: _rides.isShown ? null : _route.choose,
                ),
                _topBar(context),
                _sheet(),
              ],
            ),
          ),
        ),
      );

  Widget _topBar(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            children: [
              AppIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => _rides.isShown
                    ? _rides.hide()
                    : Navigator.maybePop(context),
              ),
              const SizedBox(width: 10),
              Expanded(child: TaxiSteps(current: _rides.isShown ? 1 : 0)),
            ],
          ),
        ),
      );

  Widget _sheet() => Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _rides.isShown
                      ? TaxiRidesSheet(
                          key: const ValueKey('taxi-rides'),
                          viewModel: _rides,
                          onBook: _book,
                        )
                      : TaxiRouteSheet(
                          key: const ValueKey('taxi-route'),
                          viewModel: _route,
                          from: _from,
                          to: _to,
                          searching: _rides.isSearching,
                          onLocate: _useMyLocation,
                          onPickTime: _pickTime,
                          onFindRides: _findRides,
                        ),
                ),
              ),
            ),
          ),
        ),
      );
}
