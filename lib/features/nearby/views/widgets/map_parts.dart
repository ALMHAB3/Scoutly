import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/places_map_view_model.dart';

/// The picture and colour of a layer; null is all of them.
(IconData, Color) mapLayerStyle(MapLayer? layer) => switch (layer) {
      null => (Icons.layers_rounded, AppColors.primary),
      MapLayer.favorites => (Icons.bookmark_rounded, AppColors.accentOrange),
      MapLayer.restaurants => (Icons.restaurant_rounded, AppColors.primary),
      MapLayer.cafes => (Icons.local_cafe_rounded, AppColors.mapCafe),
      MapLayer.attractions => (Icons.place_rounded, AppColors.accentRed),
    };

String _layerLabel(AppLocalizations l10n, MapLayer? layer) => switch (layer) {
      null => l10n.nearbyAll,
      MapLayer.favorites => l10n.favorites,
      MapLayer.restaurants => l10n.nearbyRestaurants,
      MapLayer.cafes => l10n.nearbyCafes,
      MapLayer.attractions => l10n.nearbyAttractions,
    };

/// The layers of the map, one shown at a time or all.
class MapLayerBar extends StatelessWidget {
  const MapLayerBar({super.key, required this.shown, required this.onShow});

  final MapLayer? shown;
  final ValueChanged<MapLayer?> onShow;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: MapLayer.values.length + 1,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) =>
              _chip(context, i == 0 ? null : MapLayer.values[i - 1]),
        ),
      );

  Widget _chip(BuildContext context, MapLayer? layer) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isActive = shown == layer;
    final (icon, color) = mapLayerStyle(layer);
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => onShow(layer),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isActive
                ? color
                : (isDark ? AppColors.darkSurface : AppColors.white),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.12),
                  blurRadius: 8,
                  offset: const Offset(0, 2))
            ],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 15, color: isActive ? AppColors.white : color),
            const SizedBox(width: 6),
            Text(_layerLabel(AppLocalizations.of(context), layer),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isActive
                      ? AppColors.white
                      : (isDark ? AppColors.darkTextPrimary : context.uiInk),
                )),
          ]),
        ),
      ),
    );
  }
}

/// A round marker with the picture of its layer, or how many it stands for.
class MapPlaceMarker extends StatelessWidget {
  const MapPlaceMarker({super.key, required this.place, required this.onTap});

  final MapPlace place;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = mapLayerStyle(place.layer);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.white, width: 2),
          boxShadow: [
            BoxShadow(
                color: AppColors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2))
          ],
        ),
        child: place.clusterCount == null
            ? Icon(icon, color: AppColors.white, size: 18)
            : Text(
                place.clusterCount.toString(),
                style: const TextStyle(
                  color: AppColors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }
}

/// Where the customer is.
class MyLocationDot extends StatelessWidget {
  const MyLocationDot({super.key});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.white, width: 3),
          boxShadow: [
            BoxShadow(
                color: AppColors.black.withValues(alpha: 0.3), blurRadius: 6)
          ],
        ),
      );
}

/// A message over the map with a button.
class MapNote extends StatelessWidget {
  const MapNote({
    super.key,
    required this.message,
    required this.button,
    required this.onPressed,
  });

  final String message;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Material(
          color: Colors.white,
          elevation: 3,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                  child: Text(message, style: const TextStyle(fontSize: 12))),
              TextButton(onPressed: onPressed, child: Text(button)),
            ]),
          ),
        ),
      );
}

/// What is known about a place of the map, and saving it.
class MapPlaceSheet extends StatelessWidget {
  const MapPlaceSheet({
    super.key,
    required this.place,
    required this.isSaved,
    required this.onToggleSaved,
  });

  final MapPlace place;
  final bool isSaved;
  final VoidCallback onToggleSaved;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (icon, color) = mapLayerStyle(place.layer);
    final rating = place.result?.rating;
    final phone = place.result?.phone;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(place.title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15)),
                      const SizedBox(height: 3),
                      Text(place.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              TextStyle(color: context.uiMuted, fontSize: 12)),
                    ],
                  ),
                ),
                if (rating != null)
                  Text('★ $rating',
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: color,
                          fontSize: 14)),
              ],
            ),
            if (phone != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(phone, style: TextStyle(color: context.uiMuted)),
              ),
            ],
            const SizedBox(height: 16),
            GoogleMapsButton(place: (
              latitude: place.point.latitude,
              longitude: place.point.longitude,
            )),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: AppButton.icon(
                onPressed: onToggleSaved,
                icon: Icon(isSaved
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_add_outlined),
                label: Text(isSaved ? l10n.savedPlace : l10n.savePlace),
                variant: AppButtonVariant.secondary,
                expand: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
