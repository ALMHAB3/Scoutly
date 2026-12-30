import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/app_colors.dart';
import 'google_maps_button.dart';
import 'road_route_layer.dart';
import 'ui_colors.dart';

/// One place on a [NumberedRouteMap]; without a number it is the start point.
class RoutePoint {
  final int? number;
  final String name;
  final LatLng position;

  const RoutePoint({this.number, required this.name, required this.position});
}

/// The number of a stop, or a home icon for the start point.
class RouteNumberDot extends StatelessWidget {
  final int? number;
  const RouteNumberDot(this.number, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.2),
              blurRadius: 4,
            ),
          ],
        ),
        child: number == null
            ? const Icon(Icons.home_rounded, color: AppColors.white, size: 14)
            : Text(
                '$number',
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
      );
}

/// Numbered places joined by the road route between them, in order. A tap on
/// a place offers to show it in Google Maps.
class NumberedRouteMap extends StatelessWidget {
  final List<RoutePoint> points;
  final bool showTiles;
  final RoadRouteLoader? routeLoader;

  const NumberedRouteMap({
    super.key,
    required this.points,
    this.showTiles = true,
    this.routeLoader,
  });

  @override
  Widget build(BuildContext context) {
    final positions = [for (final point in points) point.position];
    return FlutterMap(
      options: MapOptions(
        initialCenter: positions.first,
        initialZoom: 13,
        initialCameraFit: positions.length > 1
            ? CameraFit.coordinates(
                coordinates: positions,
                // Room on the right for the name labels beside each pin.
                padding: const EdgeInsets.fromLTRB(40, 50, 150, 50),
                maxZoom: 16,
              )
            : null,
      ),
      children: [
        if (showTiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.scoutly.app',
          ),
        if (positions.length > 1)
          RoadRouteLayer(
            points: positions,
            strokeWidth: 4,
            color: AppColors.primary,
            borderStrokeWidth: 2,
            borderColor: AppColors.white,
            loader: routeLoader,
          ),
        MarkerLayer(
          markers: [
            for (final point in points)
              Marker(
                point: point.position,
                width: 150,
                height: 48,
                // The dot (26 px, at the left of the 150 px row) must be
                // centered on the point: shift the row so its first 13 px sit
                // left of the point. The row is always left-to-right (label
                // after the dot) so this holds in Arabic too.
                alignment: const Alignment(1 - 26 / 150, 0),
                child: GestureDetector(
                  key: ValueKey('route-point-${point.number ?? 'start'}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showMapPointSheet(
                    context,
                    name: point.name,
                    place: (
                      latitude: point.position.latitude,
                      longitude: point.position.longitude,
                    ),
                  ),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: [
                        RouteNumberDot(point.number),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: context.uiSurface.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              point.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: context.uiInk,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
