import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/car_model.dart';
import '../../../models/car_search.dart';
import '../view_models/car_filters_view_model.dart';
import 'car_labels.dart';
import 'widgets/car_date_time_card.dart';
import 'widgets/car_price_range.dart';
import 'widgets/car_widgets.dart';

/// "Search Cars": the city chosen on the list page (the car is returned where
/// it was picked up), pickup and drop-off date and time, car type, price range
/// and features, with a live count of matching cars. Hands back a
/// [CarFilterChoice].
class CarSearchScreen extends StatefulWidget {
  final String city;
  final CarSearchParams params;
  final CarFilters filters;

  /// Cars of [city] the filters apply to.
  final List<CarModel> cars;

  /// Whether [city] is where the customer is, not one they searched for.
  final bool isCustomerCity;

  const CarSearchScreen({
    super.key,
    required this.city,
    required this.params,
    this.filters = const CarFilters(),
    this.cars = const [],
    this.isCustomerCity = true,
  });

  @override
  State<CarSearchScreen> createState() => _CarSearchScreenState();
}

class _CarSearchScreenState extends State<CarSearchScreen> {
  late final _viewModel = CarFiltersViewModel(
    params: widget.params,
    filters: widget.filters,
    cars: widget.cars,
  );

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _pickPickup() async {
    final picked = await pickCarDateTime(
      context,
      initial: _viewModel.params.pickupDate,
      first: DateTime.now(),
    );
    if (picked != null && mounted) _viewModel.setPickup(picked);
  }

  Future<void> _pickReturn(CarLabels labels) async {
    final picked = await pickCarDateTime(
      context,
      initial: _viewModel.params.returnDate,
      first: _viewModel.params.pickupDate,
    );
    if (picked == null || !mounted) return;
    if (!_viewModel.setReturn(picked)) {
      AppSnackbar.error(context, labels.dropoffAfterPickup);
    }
  }

  void _showResults() => Navigator.pop<CarFilterChoice>(
      context, (params: _viewModel.params, filters: _viewModel.filters));

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final labels = CarLabels(AppLocalizations.of(context));
    final count = _viewModel.matches;
    final params = _viewModel.params;
    final filters = _viewModel.filters;
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(
        backgroundColor: context.uiPageBackground,
        surfaceTintColor: AppColors.transparent,
        centerTitle: true,
        title: Text(
          labels.searchCars,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: context.uiInk,
          ),
        ),
        actions: [
          AppButton(
            onPressed: _viewModel.reset,
            child: Text(labels.reset),
            variant: AppButtonVariant.text,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          _pickupPlace(context, labels),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 6, top: 8),
            child: Text(
              labels.pickupCityNote,
              style: TextStyle(fontSize: 12, color: context.uiMuted),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: CarDateTimeCard(
                  label: labels.pickupDate,
                  date: labels.shortDate(params.pickupDate),
                  time: labels.time(params.pickupDate),
                  onTap: _pickPickup,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CarDateTimeCard(
                  label: labels.dropoffDate,
                  date: labels.shortDate(params.returnDate),
                  time: labels.time(params.returnDate),
                  onTap: () => _pickReturn(labels),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          AppSectionTitle(labels.carTypeTitle),
          const SizedBox(height: 10),
          CarTypeChips(
            labels: labels,
            selected: filters.carType,
            onSelected: _viewModel.setCarType,
          ),
          const SizedBox(height: 22),
          AppSectionTitle(labels.priceRange, note: labels.perDayNote),
          const SizedBox(height: 4),
          CarPriceRange(viewModel: _viewModel),
          const SizedBox(height: 18),
          AppSectionTitle(labels.features),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final feature in CarFeature.values) ...[
                if (feature != CarFeature.values.first)
                  const SizedBox(width: 10),
                Expanded(
                  child: AppFeatureTile(
                    icon: carFeatureIcon(feature),
                    label: labels.feature(feature),
                    selected: filters.features.contains(feature),
                    onTap: () => _viewModel.toggleFeature(feature),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: AppButton.label(
            key: const ValueKey('car-show-results'),
            text: labels.showResults(count),
            onPressed: count == 0 ? null : _showResults,
          ),
        ),
      ),
    );
  }

  Widget _pickupPlace(BuildContext context, CarLabels labels) => AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  Icons.radio_button_checked_rounded,
                  size: 20,
                  color: context.uiPrimary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        labels.pickupLocation,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.uiMuted,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        labels.city(widget.city),
                        key: const ValueKey('car-pickup-city'),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: context.uiInk,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.isCustomerCity)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.near_me_rounded,
                          size: 13,
                          color: context.uiPrimary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          labels.yourLocation,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: context.uiPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
}
