import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/map_search_result.dart';
import '../places_map_screen.dart';
import 'nearby_categories.dart';

/// A place in the list of what is around the customer.
class NearbyPlaceCard extends StatelessWidget {
  final MapSearchResult place;
  final List<MapSearchResult> places;
  final int index;
  final bool isSaved;
  final VoidCallback onToggleSaved;
  const NearbyPlaceCard({
    super.key,
    required this.place,
    required this.places,
    required this.index,
    required this.isSaved,
    required this.onToggleSaved,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PlacesMapScreen(
            places: places,
            selectedPlace: place,
          ),
        ),
      ),
      child: AppCard(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // Icon/category
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                gradient: AppColors.destinationGradients[
                    index % AppColors.destinationGradients.length],
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(nearbyCategoryIcon(place.category),
                  color: AppColors.white, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(place.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14)),
                  const SizedBox(height: 3),
                  Text(place.address,
                      style: TextStyle(fontSize: 12, color: context.uiMuted),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.star_rounded,
                          color: AppColors.amber, size: 14),
                      Text(' ${place.rating?.toStringAsFixed(1) ?? '-'} ',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                      Text('(${place.reviews ?? 0})',
                          style:
                              TextStyle(fontSize: 12, color: context.uiMuted)),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(nearbyCategoryLabel(l10n, place.category),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: context.uiPrimary)),
                const SizedBox(height: 6),
                Icon(Icons.chevron_right_rounded,
                    color: context.uiMuted, size: 18),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: isSaved ? l10n.removeSavedPlace : l10n.savePlace,
                  onPressed: onToggleSaved,
                  icon: Icon(
                    isSaved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_add_outlined,
                    color: context.uiPrimary,
                    size: 20,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
