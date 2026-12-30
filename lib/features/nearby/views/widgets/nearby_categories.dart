import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/nearby_view_model.dart';

IconData nearbyCategoryIcon(String category) =>
    switch (category.toLowerCase()) {
      'all' => Icons.explore_rounded,
      'landmark' || 'landmarks' => Icons.account_balance_rounded,
      'restaurant' || 'restaurants' => Icons.restaurant_rounded,
      'cafe' || 'cafes' => Icons.local_cafe_rounded,
      'attraction' || 'attractions' => Icons.attractions_rounded,
      'museum' || 'museums' => Icons.museum_rounded,
      'park' || 'parks' => Icons.park_rounded,
      'beach' || 'beaches' => Icons.beach_access_rounded,
      'shopping' => Icons.shopping_bag_rounded,
      _ => Icons.place_rounded,
    };

String nearbyCategoryLabel(AppLocalizations l10n, String category) =>
    switch (category.trim().toLowerCase()) {
      'restaurant' || 'restaurants' => l10n.nearbyCategoryRestaurant,
      'cafe' || 'cafes' => l10n.nearbyCategoryCafe,
      'museum' || 'museums' => l10n.nearbyCategoryMuseum,
      'activity' || 'activities' => l10n.nearbyCategoryActivity,
      'attraction' || 'attractions' => l10n.nearbyCategoryAttraction,
      'landmark' || 'landmarks' => l10n.nearbyCategoryLandmark,
      _ => category,
    };

/// One chip for every category of places.
class NearbyFilterChips extends StatelessWidget {
  final NearbyViewModel viewModel;
  const NearbyFilterChips({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final filters = [
      (NearbyFilter.all, l10n.nearbyAll),
      (NearbyFilter.landmark, l10n.nearbyLandmarks),
      (NearbyFilter.restaurant, l10n.nearbyRestaurants),
      (NearbyFilter.cafe, l10n.nearbyCafes),
      (NearbyFilter.attraction, l10n.nearbyAttractions),
    ];
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (filter, label) = filters[i];
          final isSelected = viewModel.filter == filter;
          final icon = nearbyCategoryIcon(filter.name);
          return AppChip(
            label: label,
            icon: icon,
            selected: isSelected,
            onTap: () => viewModel.setFilter(filter),
          );
        },
      ),
    );
  }
}
