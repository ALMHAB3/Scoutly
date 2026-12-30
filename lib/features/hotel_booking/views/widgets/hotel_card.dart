import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../models/hotel_model.dart';
import '../../../../models/hotel_search.dart';
import '../hotel_labels.dart';
import 'hotel_widgets.dart';

/// A hotel of the results: photo, rating, price per night and amenities.
class HotelCard extends StatelessWidget {
  final HotelModel hotel;
  final int rooms;
  final HotelLabels labels;
  final VoidCallback onTap;

  const HotelCard({
    super.key,
    required this.hotel,
    required this.rooms,
    required this.labels,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final soldOut = isHotelSoldOut(hotel, rooms);
    final partner = hotel.partnerName?.trim() ?? '';
    return Semantics(
      button: true,
      label: '${hotel.name}, ${hotelNightlyLabel(context, hotel, labels)}'
          '${partner.isEmpty ? '' : ', ${labels.providedBy(partner)}'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  HotelPhoto(
                    hotel: hotel,
                    height: 170,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(16)),
                  ),
                  PositionedDirectional(
                    top: 12,
                    end: 12,
                    child: AppRatingBadge(
                      rating: hotel.hasGoogleRating ? hotel.rating : 0,
                    ),
                  ),
                  if (hotel.distanceMeters != null)
                    PositionedDirectional(
                      top: 12,
                      start: 12,
                      child: AppPill(
                        icon: Icons.near_me_rounded,
                        text: labels.kmAway(hotel.distanceMeters!),
                      ),
                    )
                  else if (hotel.isFeatured)
                    PositionedDirectional(
                      top: 12,
                      start: 12,
                      child: AppPill(
                        icon: Icons.workspace_premium_rounded,
                        text: labels.featured,
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                hotel.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: context.uiInk,
                                ),
                              ),
                              const SizedBox(height: 4),
                              HotelRatingLine(hotel: hotel),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        HotelNightlyPrice(
                          hotel: hotel,
                          labels: labels,
                          fontSize: 16,
                        ),
                      ],
                    ),
                    if (hotel.address.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.location_on_outlined,
                              size: 15, color: context.uiMuted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              hotel.address,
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
                    ],
                    if (hotel.amenities.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final amenity in hotel.amenities.take(3))
                            _AmenityChip(amenity),
                          if (hotel.amenities.length > 3)
                            _AmenityChip('+${hotel.amenities.length - 3}',
                                showIcon: false),
                        ],
                      ),
                    ],
                    if (soldOut) ...[
                      const SizedBox(height: 8),
                      Text(
                        labels.soldOut,
                        style: TextStyle(
                          color: context.uiDanger,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (partner.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Divider(height: 1, color: context.uiBorder),
                      const SizedBox(height: 10),
                      HotelProviderLine(hotel: hotel, labels: labels),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AmenityChip extends StatelessWidget {
  final String text;
  final bool showIcon;
  const _AmenityChip(this.text, {this.showIcon = true});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showIcon) ...[
              Icon(hotelAmenityIcon(text), size: 12, color: context.uiPrimary),
              const SizedBox(width: 4),
            ],
            Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.uiPrimary,
              ),
            ),
          ],
        ),
      );
}
