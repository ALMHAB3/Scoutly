import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/road_route_layer.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/transfer_model.dart';
import '../widgets/taxi_ride_status_card.dart';

/// One booked taxi ride, laid out like ride-hailing apps: the route on a map,
/// and a sheet with the ride status, the driver and car, quick actions and
/// the trip timeline.
///
/// Everything shown comes from the booking. There is no live driver
/// location: the map shows the booked route, and the driver block stays a
/// "driver will be assigned" note until the taxi partner assigns one.
class TaxiRideScreen extends StatefulWidget {
  final TransferModel ride;

  /// Off in widget tests, which have no network for map tiles.
  final bool showMapTiles;

  /// Fixed clock for tests; defaults to the current time.
  final DateTime Function()? clock;

  const TaxiRideScreen({
    super.key,
    required this.ride,
    this.showMapTiles = true,
    this.clock,
  });

  @override
  State<TaxiRideScreen> createState() => _TaxiRideScreenState();
}

class _TaxiRideScreenState extends State<TaxiRideScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.clock == null) {
      _timer = Timer.periodic(
          const Duration(seconds: 30), (_) => mounted ? setState(() {}) : null);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  TransferModel get ride => widget.ride;

  Future<void> _launch(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No phone or SMS app (for example on a tablet): nothing to do.
    }
  }

  Future<void> _share(AppLocalizations l10n) async {
    final material = MaterialLocalizations.of(context);
    final pickupAt = ride.pickupTimeOrNow;
    final when =
        '${material.formatShortMonthDay(pickupAt)} · '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(pickupAt))}';
    final lines = [
      l10n.taxiShareText(ride.pickupLocation, ride.dropoffLocation, when),
      if (ride.hasDriver) l10n.taxiShareDriver(ride.driverName!.trim()),
      if (ride.vehiclePlate != null)
        '${l10n.taxiPlateLabel}: ${ride.vehiclePlate}',
    ];
    await Share.share(lines.join('\n'));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final now = (widget.clock ?? DateTime.now)();
    final phase = taxiRidePhase(ride, now);
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      body: Stack(
        children: [
          Positioned.fill(
            child: _RouteMap(ride: ride, showTiles: widget.showMapTiles),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  AppIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  AppIconButton(
                    icon: Icons.ios_share_rounded,
                    tooltip: l10n.taxiShareRide,
                    onPressed: () => _share(l10n),
                  ),
                ],
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.5,
            minChildSize: 0.32,
            maxChildSize: 0.92,
            builder: (context, scroll) => DecoratedBox(
              decoration: BoxDecoration(
                color: context.uiSurface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
                boxShadow: const [
                  BoxShadow(color: AppColors.shadowSoft, blurRadius: 18),
                ],
              ),
              child: ListView(
                key: const ValueKey('taxi-ride-sheet'),
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.uiBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TaxiRideStatusCard(ride: ride, clock: widget.clock),
                  const SizedBox(height: 14),
                  _DriverBlock(ride: ride),
                  const SizedBox(height: 12),
                  _QuickActions(
                    phone: phase == TaxiRidePhase.finished
                        ? null
                        : ride.driverPhone,
                    onCall: (phone) => _launch(Uri(scheme: 'tel', path: phone)),
                    onMessage: (phone) =>
                        _launch(Uri(scheme: 'sms', path: phone)),
                    onShare: () => _share(l10n),
                  ),
                  const SizedBox(height: 18),
                  AppSectionTitle(l10n.taxiTimelineTitle),
                  const SizedBox(height: 10),
                  _Timeline(ride: ride, phase: phase),
                  const SizedBox(height: 18),
                  _PaymentRow(ride: ride),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The booked route on a map, or a calm placeholder for rides booked before
/// route points were saved.
class _RouteMap extends StatelessWidget {
  final TransferModel ride;
  final bool showTiles;
  const _RouteMap({required this.ride, required this.showTiles});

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
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.white, width: 4),
                ),
              ),
            ),
            Marker(
              point: dropoff,
              width: 24,
              height: 24,
              child: Container(
                decoration: BoxDecoration(
                  color: context.uiInk,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: AppColors.white, width: 4),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Driver photo, name and rating, the car with its colour, and the plate in
/// a large box, which is what a rider looks for at the curb.
class _DriverBlock extends StatelessWidget {
  final TransferModel ride;
  const _DriverBlock({required this.ride});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final company = ride.partnerName ?? ride.providerName;
    final car = [
      if (ride.vehicleColor != null) ride.vehicleColor!,
      ride.vehicleName.isNotEmpty ? ride.vehicleName : ride.vehicleType,
    ].join(' · ');

    if (!ride.hasDriver) {
      return AppCard(
        key: const ValueKey('taxi-driver-pending'),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: context.uiTint,
              child:
                  Icon(Icons.person_search_rounded, color: context.uiPrimary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.taxiDriverPending,
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: context.uiInk),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    l10n.taxiDriverPendingSub(company),
                    style: TextStyle(fontSize: 12.5, color: context.uiMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final name = ride.driverName!.trim();
    return AppCard(
      key: const ValueKey('taxi-driver-card'),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          ClipOval(
            child: SizedBox(
              width: 56,
              height: 56,
              child: ride.driverPhotoUrl != null
                  ? AppNetworkImage(
                      url: ride.driverPhotoUrl,
                      fallbackIcon: Icons.person_rounded,
                      fallbackGradient: AppColors.primaryGradient,
                    )
                  : ColoredBox(
                      color: context.uiTint,
                      child: Center(
                        child: Text(
                          _initials(name),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: context.uiPrimary,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: context.uiInk,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (ride.driverRating != null) ...[
                      const Icon(Icons.star_rounded,
                          size: 14, color: AppColors.amber),
                      Text(
                        ' ${ride.driverRating!.toStringAsFixed(1)} · ',
                        style: TextStyle(fontSize: 12, color: context.uiMuted),
                      ),
                    ],
                    Flexible(
                      child: Text(
                        company,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: context.uiMuted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  car,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: context.uiInk,
                  ),
                ),
              ],
            ),
          ),
          if (ride.vehiclePlate != null) ...[
            const SizedBox(width: 10),
            Semantics(
              label: '${l10n.taxiPlateLabel} ${ride.vehiclePlate}',
              child: Container(
                key: const ValueKey('taxi-plate'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: context.uiPageBackground,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: context.uiInk, width: 1.5),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.taxiPlateLabel,
                      style: TextStyle(fontSize: 12, color: context.uiMuted),
                    ),
                    Text(
                      ride.vehiclePlate!,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                        color: context.uiInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Call, message and share. Call and message need the driver's number, so
/// they appear only once the partner has added it.
class _QuickActions extends StatelessWidget {
  final String? phone;
  final void Function(String phone) onCall;
  final void Function(String phone) onMessage;
  final VoidCallback onShare;

  const _QuickActions({
    required this.phone,
    required this.onCall,
    required this.onMessage,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final number = phone?.trim();
    final hasPhone = number != null && number.isNotEmpty;
    return Row(
      children: [
        if (hasPhone) ...[
          Expanded(
            child: _ActionTile(
              key: const ValueKey('taxi-call'),
              icon: Icons.call_rounded,
              label: l10n.taxiCallDriver,
              onTap: () => onCall(number),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ActionTile(
              key: const ValueKey('taxi-message'),
              icon: Icons.chat_bubble_outline_rounded,
              label: l10n.taxiMessageDriver,
              onTap: () => onMessage(number),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: _ActionTile(
            icon: Icons.ios_share_rounded,
            label: l10n.taxiShareRide,
            onTap: onShare,
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionTile(
      {super.key,
      required this.icon,
      required this.label,
      required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: context.uiTint,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: context.uiPrimary),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.uiPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Booked → driver assigned → pickup → drop-off, with the times the booking
/// holds. Drop-off is the pickup time plus the booked duration.
class _Timeline extends StatelessWidget {
  final TransferModel ride;
  final TaxiRidePhase phase;
  const _Timeline({required this.ride, required this.phase});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final pickupAt = ride.pickupTimeOrNow;
    String time(DateTime value) =>
        material.formatTimeOfDay(TimeOfDay.fromDateTime(value));
    final dropoffAt = pickupAt.add(
        Duration(minutes: ride.durationMinutes > 0 ? ride.durationMinutes : 60));
    final pickedUp =
        phase == TaxiRidePhase.onRide || phase == TaxiRidePhase.finished;
    final steps = [
      (l10n.taxiTimelineBooked, null, true),
      (
        l10n.taxiTimelineDriver,
        ride.hasDriver ? ride.driverName!.trim() : l10n.taxiTimelineWaiting,
        ride.hasDriver,
      ),
      (
        '${l10n.transferPickupLabel} · ${time(pickupAt)}',
        ride.pickupLocation,
        pickedUp,
      ),
      (
        '${l10n.transferDropoffLabel} · ${time(dropoffAt)}',
        ride.dropoffLocation,
        phase == TaxiRidePhase.finished,
      ),
    ];
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _TimelineStep(
            title: steps[i].$1,
            subtitle: steps[i].$2,
            done: steps[i].$3,
            last: i == steps.length - 1,
          ),
      ],
    );
  }
}

class _TimelineStep extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool done;
  final bool last;
  const _TimelineStep({
    required this.title,
    required this.subtitle,
    required this.done,
    required this.last,
  });

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 24,
              child: Column(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: done ? AppColors.primary : context.uiSurface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: done ? AppColors.primary : context.uiBorder,
                        width: 2,
                      ),
                    ),
                    child: done
                        ? const Icon(Icons.check_rounded,
                            size: 12, color: AppColors.white)
                        : null,
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 2,
                        color: done ? AppColors.primary : context.uiBorder,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: done ? context.uiInk : context.uiMuted,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        style:
                            TextStyle(fontSize: 12.5, color: context.uiMuted),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

class _PaymentRow extends StatelessWidget {
  final TransferModel ride;
  const _PaymentRow({required this.ride});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(Icons.payments_outlined, color: context.uiPrimary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.taxiPaidLabel,
              style:
                  TextStyle(fontWeight: FontWeight.w700, color: context.uiInk),
            ),
          ),
          CurrencyAmountText(
            amount: ride.priceUSD,
            style: TextStyle(fontWeight: FontWeight.w800, color: context.uiInk),
          ),
        ],
      ),
    );
  }
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  return parts.take(2).map((p) => p.characters.first.toUpperCase()).join();
}
