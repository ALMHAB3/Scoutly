import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/road_route_layer.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../models/transfer_model.dart';

/// The booked route on a map, or a calm placeholder for rides booked before
/// route points were saved.
class TaxiRideMap extends StatelessWidget {
  final TransferModel ride;
  final bool showTiles;
  const TaxiRideMap({super.key, required this.ride, required this.showTiles});

  @override
  Widget build(BuildContext context) {
    if (!ride.hasRoutePoints) {
      return DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        child: Align(
          alignment: const Alignment(0, -0.45),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.local_taxi_rounded,
                  size: 54, color: AppColors.white70),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  '${ride.pickupLocation}  →  ${ride.dropoffLocation}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final pickup = LatLng(ride.pickupLat!, ride.pickupLng!);
    final dropoff = LatLng(ride.dropoffLat!, ride.dropoffLng!);
    return FlutterMap(
      key: const ValueKey('taxi-ride-map'),
      options: MapOptions(
        initialCameraFit: CameraFit.coordinates(
          coordinates: [pickup, dropoff],
          // Room for the top buttons and the sheet that covers the lower half.
          padding: const EdgeInsets.fromLTRB(48, 110, 48, 380),
          maxZoom: 15,
        ),
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        if (showTiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.scoutly.app',
          ),
        RoadRouteLayer(
          points: [pickup, dropoff],
          strokeWidth: 5,
          color: AppColors.primary,
          borderStrokeWidth: 2,
          borderColor: AppColors.white,
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: pickup,
              width: 24,
              height: 24,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showMapPointSheet(
                  context,
                  name: ride.pickupLocation,
                  place: (
                    latitude: pickup.latitude,
                    longitude: pickup.longitude
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.white, width: 4),
                  ),
                ),
              ),
            ),
            Marker(
              point: dropoff,
              width: 24,
              height: 24,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showMapPointSheet(
                  context,
                  name: ride.dropoffLocation,
                  place: (
                    latitude: dropoff.latitude,
                    longitude: dropoff.longitude
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: context.uiInk,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: AppColors.white, width: 4),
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
