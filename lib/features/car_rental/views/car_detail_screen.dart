import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/booking_load_error.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/car_search.dart';
import '../view_models/car_detail_view_model.dart';
import 'car_booking_screen.dart';
import 'car_labels.dart';
import 'widgets/car_specs.dart';
import 'widgets/car_widgets.dart';

/// Car details: photo, price per day, features, about and specs, Book Now.
/// The [CarChoice] is the argument of the route.
class CarDetailScreen extends StatelessWidget {
  const CarDetailScreen({super.key, this.create = CarDetailViewModel.new});

  final CarDetailViewModel Function(CarChoice choice) create;

  Future<void> _toggleSaved(
      BuildContext context, CarDetailViewModel viewModel) async {
    final labels = CarLabels(AppLocalizations.of(context));
    final saved = await viewModel.toggleSaved();
    if (!context.mounted) return;
    AppSnackbar.success(
      context,
      saved ? labels.savedToFavorites : labels.removedFromFavorites,
    );
  }

  void _book(BuildContext context, CarDetailViewModel viewModel) =>
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CarBookingScreen(
              car: viewModel.car, params: viewModel.choice.params),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final choice = ModalRoute.of(context)?.settings.arguments;
    if (choice is! CarChoice) return const BookingLoadError();
    return ViewModelBuilder(create: () => create(choice), builder: _page);
  }

  Widget _page(BuildContext context, CarDetailViewModel viewModel) {
    final car = viewModel.car;
    final labels = CarLabels(AppLocalizations.of(context));
    final name = '${car.brand} ${car.model}'.trim();
    final soldOut = viewModel.isSoldOut;
    final features = viewModel.features;

    return Scaffold(
      backgroundColor: context.uiPageBackground,
      body: ScoutlyRefreshIndicator(
        onRefresh: viewModel.refresh,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Stack(
                children: [
                  CarPhoto(car: car, height: 300, fit: BoxFit.cover),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          AppIconButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: MaterialLocalizations.of(context)
                                .backButtonTooltip,
                            onPressed: () => Navigator.maybePop(context),
                          ),
                          const Spacer(),
                          AppIconButton(
                            icon: viewModel.isSaved
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color:
                                viewModel.isSaved ? AppColors.accentRed : null,
                            tooltip: viewModel.isSaved
                                ? labels.removedFromFavorites
                                : labels.savedToFavorites,
                            onPressed: () => _toggleSaved(context, viewModel),
                          ),
                        ],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    end: 16,
                    bottom: 16,
                    child: AppRatingBadge(rating: car.rating),
                  ),
                ],
              ),
            ),
            SliverToBoxAdapter(
              child: Container(
                decoration: BoxDecoration(
                  color: context.uiSurface,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                transform: Matrix4.translationValues(0, -18, 0),
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: context.uiInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        CarDailyPrice(car: car, labels: labels, fontSize: 20),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      carSpecLine(labels, car),
                      style: TextStyle(fontSize: 12.5, color: context.uiMuted),
                    ),
                    if ((car.partnerName ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      CarProviderLine(car: car, labels: labels, fontSize: 13),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: context.uiMuted,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            car.distanceMeters == null
                                ? car.pickupPlace
                                : '${car.pickupPlace} · '
                                    '${labels.kmAway(car.distanceMeters!)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: context.uiMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (features.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          for (var i = 0; i < features.length; i++) ...[
                            if (i > 0) const SizedBox(width: 10),
                            Expanded(
                              child: AppFeatureTile(
                                icon: carFeatureIcon(features[i]),
                                label: labels.feature(features[i]),
                              ),
                            ),
                          ],
                          // Keep tiles the same width as in a full row of 4.
                          for (var i = features.length; i < 4; i++) ...[
                            const SizedBox(width: 10),
                            const Expanded(child: SizedBox()),
                          ],
                        ],
                      ),
                    ],
                    const SizedBox(height: 22),
                    Text(
                      labels.aboutCar,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: context.uiInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      car.description.isNotEmpty
                          ? car.description
                          : labels.about(name, car.pickupLocation),
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: context.uiMuted,
                      ),
                    ),
                    const SizedBox(height: 18),
                    CarSpecs(car: car, labels: labels),
                    if (car.latitude != null && car.longitude != null) ...[
                      const SizedBox(height: 22),
                      Text(
                        labels.pickupPoint,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: context.uiInk,
                        ),
                      ),
                      const SizedBox(height: 10),
                      AppPlaceMap(
                          latitude: car.latitude!,
                          longitude: car.longitude!,
                          address: car.pickupPlace,
                          addressIcon: Icons.directions_car_filled_rounded),
                    ],
                  ],
                ).animate().fade(duration: 250.ms),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        color: context.uiSurface,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
            child: AppButton.label(
              key: const ValueKey('car-book-now'),
              text: soldOut ? labels.soldOut : labels.bookNow,
              onPressed: soldOut ? null : () => _book(context, viewModel),
            ),
          ),
        ),
      ),
    );
  }
}
