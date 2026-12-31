import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/booking_load_error.dart';
import '../../../global_widgets/review_form_sheet.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/hotel_search.dart';
import '../view_models/hotel_detail_view_model.dart';
import 'hotel_booking_screen.dart';
import 'hotel_labels.dart';
import 'widgets/hotel_offers.dart';
import 'widgets/hotel_photos.dart';
import 'widgets/hotel_reviews.dart';
import 'widgets/hotel_widgets.dart';

/// Hotel details: photos, favorite, price per night, amenities, about, room
/// rates, reviews, location and Book Now (same design as the car details).
/// The [HotelChoice] is the argument of the route.
class HotelDetailScreen extends StatelessWidget {
  const HotelDetailScreen({super.key, this.create = HotelDetailViewModel.new});

  final HotelDetailViewModel Function(HotelChoice choice) create;

  void _writeReview(BuildContext context, HotelDetailViewModel viewModel) =>
      ReviewFormSheet.show(
        context,
        itemId: viewModel.hotel.id,
        itemType: 'hotel',
        onSubmitted: viewModel.loadReviews,
      );

  Future<void> _toggleSaved(
      BuildContext context, HotelDetailViewModel viewModel) async {
    final labels = HotelLabels(AppLocalizations.of(context));
    final saved = await viewModel.toggleSaved();
    if (!context.mounted) return;
    AppSnackbar.success(
      context,
      saved ? labels.savedToFavorites : labels.removedFromFavorites,
    );
  }

  void _book(BuildContext context, HotelDetailViewModel viewModel) =>
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => HotelBookingScreen(
              hotel: viewModel.hotel, params: viewModel.choice.params),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final choice = ModalRoute.of(context)?.settings.arguments;
    if (choice is! HotelChoice) return const BookingLoadError();
    return ViewModelBuilder(
      create: () => create(choice)..loadReviews(),
      builder: _page,
    );
  }

  Widget _page(BuildContext context, HotelDetailViewModel viewModel) {
    final labels = HotelLabels(AppLocalizations.of(context));
    final hotel = viewModel.hotel;

    return Scaffold(
      backgroundColor: context.uiPageBackground,
      body: ScoutlyRefreshIndicator(
        onRefresh: viewModel.refresh,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Stack(
                children: [
                  HotelPhotos(hotel: hotel),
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
                    bottom: 30,
                    child: AppRatingBadge(
                      rating: hotel.hasGoogleRating ? hotel.rating : 0,
                    ),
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
                            hotel.name,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: context.uiInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        HotelNightlyPrice(
                          hotel: hotel,
                          labels: labels,
                          fontSize: 20,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        HotelStars(stars: hotel.starRating, size: 15),
                        if (hotel.starRating > 0) const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            hotel.hasGoogleRating
                                ? '${hotel.rating.toStringAsFixed(1)} · '
                                    '${labels.reviewsCount(hotel.reviewCount)}'
                                : labels.ratingUnavailable,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: context.uiMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if ((hotel.partnerName ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      HotelProviderLine(
                          hotel: hotel, labels: labels, fontSize: 13),
                    ],
                    if (hotel.address.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.location_on_outlined,
                              size: 16, color: context.uiMuted),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              hotel.distanceMeters == null
                                  ? hotel.address
                                  : '${hotel.address} · '
                                      '${labels.kmAway(hotel.distanceMeters!)}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.uiMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (hotel.amenities.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      AppSectionTitle(labels.amenities),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, box) {
                          final width = (box.maxWidth - 20) / 3;
                          return Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final amenity in hotel.amenities)
                                SizedBox(
                                  width: width,
                                  child: AppFeatureTile(
                                    icon: hotelAmenityIcon(amenity),
                                    label: amenity,
                                    maxLines: 2,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 22),
                    AppSectionTitle(labels.about),
                    const SizedBox(height: 8),
                    Text(
                      hotel.description.isEmpty
                          ? labels.defaultDescription
                          : hotel.description,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: context.uiMuted,
                      ),
                    ),
                    if (hotel.offers.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      AppSectionTitle(labels.roomRates),
                      const SizedBox(height: 10),
                      HotelOffers(hotel: hotel),
                    ],
                    const SizedBox(height: 22),
                    HotelReviews(
                      viewModel: viewModel,
                      onWrite: () => _writeReview(context, viewModel),
                    ),
                    if (hotel.latitude != null &&
                        hotel.longitude != null &&
                        !(hotel.latitude == 0 && hotel.longitude == 0)) ...[
                      const SizedBox(height: 22),
                      AppSectionTitle(labels.location),
                      const SizedBox(height: 10),
                      AppPlaceMap(
                        latitude: hotel.latitude!,
                        longitude: hotel.longitude!,
                        address: hotel.address,
                        addressIcon: Icons.hotel_rounded,
                      ),
                    ],
                    const SizedBox(height: 8),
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
              key: const ValueKey('hotel-book-now'),
              text: viewModel.isSoldOut ? labels.soldOut : labels.bookNow,
              onPressed:
                  viewModel.canBook ? () => _book(context, viewModel) : null,
            ),
          ),
        ),
      ),
    );
  }
}
