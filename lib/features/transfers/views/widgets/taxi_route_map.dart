import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/road_route_layer.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// The map behind the steps, with both stops and the road between them.
class TaxiRouteMap extends StatelessWidget {
  const TaxiRouteMap({
    super.key,
    required this.map,
    required this.from,
    required this.to,
    required this.onReady,
    required this.onTap,
    required this.showTiles,
  });

  static const _defaultCenter = LatLng(32.3754, 15.0925); // Misrata

  final MapController map;
  final LatLng? from;
  final LatLng? to;
  final VoidCallback onReady;

  /// Null while a tap sets no stop.
  final ValueChanged<LatLng>? onTap;
  final bool showTiles;

  @override
  Widget build(BuildContext context) {
    final from = this.from, to = this.to;
    return FlutterMap(
      mapController: map,
      options: MapOptions(
        initialCenter: from ?? to ?? _defaultCenter,
        initialZoom: 13,
        onMapReady: onReady,
        onTap: onTap == null ? null : (_, point) => onTap!(point),
      ),
      children: [
        if (showTiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.scoutly.app',
          ),
        if (from != null && to != null)
          RoadRouteLayer(
            points: [from, to],
            strokeWidth: 5,
            color: AppColors.primary,
            borderStrokeWidth: 2,
            borderColor: AppColors.white,
          ),
        MarkerLayer(
          markers: [
            if (from != null)
              Marker(
                point: from,
                width: 26,
                height: 26,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showMapPointSheet(
                    context,
                    name: AppLocalizations.of(context).taxiPickup,
                    place: (latitude: from.latitude, longitude: from.longitude),
                  ),
                  child: const _PickupDot(),
                ),
              ),
            if (to != null)
              Marker(
                point: to,
                width: 46,
                height: 46,
                alignment: Alignment.topCenter,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showMapPointSheet(
                    context,
                    name: AppLocalizations.of(context).taxiDestination,
                    place: (latitude: to.latitude, longitude: to.longitude),
                  ),
                  child: Icon(
                    Icons.location_on_rounded,
                    size: 46,
                    color: context.uiDanger,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _PickupDot extends StatelessWidget {
  const _PickupDot();

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.white, width: 4),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.25),
              blurRadius: 6,
            ),
          ],
        ),
      );
}
