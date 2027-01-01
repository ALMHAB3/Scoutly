import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/services/current_location_service.dart';
import '../../../core/services/location_settings_service.dart';
import '../../../global_widgets/on_return.dart';
import '../../../global_widgets/place_suggestions.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/car_model.dart';
import '../../../models/car_search.dart';
import '../../../routes/app_routes.dart';
import '../../notifications/views/notifications_screen.dart';
import '../view_models/cars_view_model.dart';
import 'car_labels.dart';
import 'car_search_screen.dart';
import 'widgets/car_card.dart';
import 'widgets/car_search_bar.dart';
import 'widgets/car_widgets.dart';

/// Car rental home: "Find Your Perfect Drive" with the cars of the city the
/// customer is in, nearest first. The search field finds cars by name and
/// switches to another city.
class CarRentalScreen extends StatefulWidget {
  const CarRentalScreen({super.key, this.create = CarsViewModel.new});

  final CarsViewModel Function() create;

  @override
  State<CarRentalScreen> createState() => _CarRentalScreenState();
}

class _CarRentalScreenState extends State<CarRentalScreen> {
  late final _viewModel = widget.create();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _viewModel.locate();
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  void _pickCity(String city) {
    _searchFocus.unfocus();
    _search.text = CarLabels(AppLocalizations.of(context)).city(city);
    _viewModel.pickCity(city);
  }

  void _submitSearch(String text) {
    final city = _viewModel.cityFor(text);
    if (city != null) {
      _pickCity(city);
    } else if (text.trim().isEmpty) {
      _clearSearch();
    }
  }

  void _clearSearch() {
    _search.clear();
    _viewModel.clearSearch();
  }

  Future<void> _openFilters() async {
    final city = _viewModel.city;
    if (city == null) {
      _viewModel.locate();
      return;
    }
    final choice = await Navigator.push<CarFilterChoice>(
      context,
      MaterialPageRoute(
        builder: (_) => CarSearchScreen(
          city: city,
          params: _viewModel.params,
          filters: _viewModel.filters,
          cars: _viewModel.carsToFilter,
          isCustomerCity: _viewModel.isHome,
        ),
      ),
    );
    if (choice != null && mounted) _viewModel.apply(choice);
  }

  void _openCar(CarModel car) => Navigator.pushNamed(
        context,
        AppRoutes.carDetail,
        arguments: (car: car, params: _viewModel.params),
      );

  @override
  Widget build(BuildContext context) {
    final labels = CarLabels(AppLocalizations.of(context));
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      body: SafeArea(
        bottom: false,
        child: OnReturn(
          onReturn: _viewModel.lookAgain,
          child: ListenableBuilder(
            listenable: _viewModel,
            builder: (context, _) => ScoutlyRefreshIndicator(
              onRefresh: _viewModel.refresh,
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    sliver: SliverList.list(children: _header(context, labels)),
                  ),
                  _cars(context, labels),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _header(BuildContext context, CarLabels labels) {
    final cities = _viewModel.cities;
    return [
      _TopBar(
        onBack: () => Navigator.maybePop(context),
        onNotifications: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const NotificationsScreen()),
        ),
      ),
      const SizedBox(height: 14),
      Text.rich(
        TextSpan(children: [
          TextSpan(text: '${labels.findYour}\n'),
          TextSpan(
            text: labels.perfectDrive,
            style: TextStyle(color: context.uiPrimary),
          ),
        ]),
        style: TextStyle(
          fontSize: 30,
          height: 1.15,
          fontWeight: FontWeight.w800,
          color: context.uiInk,
        ),
      ).animate().fade(duration: 250.ms),
      const SizedBox(height: 18),
      CarSearchBar(
        labels: labels,
        controller: _search,
        focusNode: _searchFocus,
        filtersActive: _viewModel.isFiltered,
        onChanged: _viewModel.search,
        onSubmitted: _submitSearch,
        onClear: _clearSearch,
        onFilters: _openFilters,
      ),
      if (cities.isNotEmpty)
        PlaceSuggestions(children: [
          for (final city in cities)
            PlaceSuggestionTile(
              key: ValueKey('car-city-${city.name}'),
              name: labels.city(city.name),
              country: labels.libya,
              typed: _viewModel.query,
              onTap: () => _pickCity(city.name),
            ),
        ]),
      const SizedBox(height: 22),
      _heading(context, labels, _viewModel.city),
      const SizedBox(height: 12),
      CarTypeChips(
        labels: labels,
        selected: _viewModel.filters.carType,
        onSelected: _viewModel.setCarType,
      ),
      const SizedBox(height: 16),
    ];
  }

  Widget _heading(BuildContext context, CarLabels labels, String? city) => Row(
        children: [
          Expanded(
            child: Text(
              labels.popularCars,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: context.uiInk,
              ),
            ),
          ),
          if (city != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.near_me_rounded,
                    size: 14,
                    color: context.uiMuted,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      labels.city(city),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.uiMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );

  Widget _cars(BuildContext context, CarLabels labels) =>
      switch (_viewModel.stage) {
        CarsStage.locating => _busy(context, text: labels.locating),
        CarsStage.loading => _busy(context),
        CarsStage.noPlace => _noPlace(labels),
        CarsStage.failed => _Message(
            text: labels.loadFailed,
            action: labels.retry,
            onAction: _viewModel.reload,
          ),
        // The city is offered above; that is no failed search.
        CarsStage.cityTyped =>
          const SliverToBoxAdapter(child: SizedBox.shrink()),
        CarsStage.noMatch => _Message(
            icon: Icons.search_off_rounded,
            text: labels.noMatches(_viewModel.query),
            action: labels.clearSearch,
            onAction: _clearSearch,
          ),
        CarsStage.emptyCity =>
          _Message(text: labels.noCarsInCity(_viewModel.city!)),
        CarsStage.filteredOut => _Message(
            text: labels.noCars,
            action: _viewModel.isFiltered ? labels.clearFilters : null,
            onAction: _viewModel.clearFilters,
          ),
        CarsStage.cars => _list(context, labels),
      };

  Widget _noPlace(CarLabels labels) {
    final error = _viewModel.locationError;
    // The phone does not ask again for these; only its settings help.
    final inSettings = LocationSettingsService.isSupported &&
        (error == CurrentLocationError.serviceDisabled ||
            error == CurrentLocationError.permissionDeniedForever);
    return _Message(
      icon: Icons.location_off_outlined,
      text: [
        labels.needLocation,
        if (_locationProblem(labels.l10n) case final problem?) problem,
      ].join('\n'),
      action: inSettings ? labels.l10n.openSettings : labels.enableLocation,
      onAction: inSettings
          ? () => LocationSettingsService.openFor(error!)
          : _viewModel.locate,
    );
  }

  String? _locationProblem(AppLocalizations l10n) =>
      switch (_viewModel.locationError) {
        null => _viewModel.isFarFromCities ? l10n.currentCityUnavailable : null,
        CurrentLocationError.serviceDisabled =>
          l10n.nearbyLocationServiceDisabled,
        CurrentLocationError.permissionDenied =>
          l10n.nearbyLocationPermissionDenied,
        CurrentLocationError.permissionDeniedForever =>
          l10n.nearbyLocationPermissionDeniedForever,
        CurrentLocationError.unableToDetermine =>
          l10n.nearbyLocationUnableToDetermine,
      };

  Widget _busy(BuildContext context, {String? text}) => SliverPadding(
        padding: const EdgeInsets.only(top: 40),
        sliver: SliverToBoxAdapter(
          child: Column(
            children: [
              const ScoutlyLoadingIndicator(),
              if (text != null) ...[
                const SizedBox(height: 12),
                Text(text, style: TextStyle(color: context.uiMuted)),
              ],
            ],
          ),
        ),
      );

  Widget _list(BuildContext context, CarLabels labels) {
    final rows = [
      for (final group in _viewModel.groups) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Text(
            carKindHeadings[group.kind] ?? group.kind,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        for (final car in group.cars)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child:
                CarCard(car: car, labels: labels, onTap: () => _openCar(car)),
          ),
      ],
    ];
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      sliver: SliverList.builder(
          itemCount: rows.length, itemBuilder: (_, index) => rows[index]),
    );
  }
}

class _TopBar extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onNotifications;

  const _TopBar({required this.onBack, required this.onNotifications});

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: material.backButtonTooltip,
          onPressed: onBack,
          icon: Icon(Icons.arrow_back_rounded, color: context.uiInk),
        ),
        const Spacer(),
        IconButton(
          tooltip: AppLocalizations.of(context).notificationsTitle,
          onPressed: onNotifications,
          icon: Icon(
            Icons.notifications_none_rounded,
            color: context.uiInk,
          ),
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  const _Message({
    this.icon = Icons.directions_car_outlined,
    required this.text,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
        child: AppEmptyState(
          icon: icon,
          title: text,
          actions: [
            if (action != null)
              AppButton.label(
                  text: action!, expand: false, onPressed: onAction),
          ],
        ),
      );
}
