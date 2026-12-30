import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/taxi_route_view_model.dart';

/// "~2h 55m drive".
String taxiDriveTime(AppLocalizations l10n, int minutes) =>
    l10n.taxiDriveMinutes(minutes < 60
        ? l10n.transferMinutes(minutes)
        : l10n.flightDurationShort(minutes ~/ 60, minutes % 60));

/// The first step: the stops, the distance, the time and the passengers.
class TaxiRouteSheet extends StatelessWidget {
  const TaxiRouteSheet({
    super.key,
    required this.viewModel,
    required this.from,
    required this.to,
    required this.searching,
    required this.onLocate,
    required this.onPickTime,
    required this.onFindRides,
  });

  final TaxiRouteViewModel viewModel;
  final TextEditingController from;
  final TextEditingController to;
  final bool searching;
  final VoidCallback onLocate;
  final VoidCallback onPickTime;
  final VoidCallback onFindRides;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final km = viewModel.distanceKm;
    final pickingPickup = viewModel.target == TaxiStop.pickup;
    final pickupTime = viewModel.pickupTime;
    final date = MaterialLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: _MapHint(
                  text: pickingPickup
                      ? l10n.taxiSelectPickupOnMap
                      : l10n.taxiTapMapHint,
                ),
              ),
            ),
            const SizedBox(width: 10),
            AppIconButton(
              key: const ValueKey('taxi-my-location'),
              icon: Icons.my_location_rounded,
              tooltip: l10n.taxiUseCurrentLocation,
              onPressed: viewModel.isLocating ? null : onLocate,
            ),
          ],
        ),
        const SizedBox(height: 10),
        AppCard(
          radius: 24,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PointRow(
                key: const ValueKey('taxi-pickup'),
                icon: Icons.my_location_rounded,
                iconColor: context.uiPrimary,
                label: viewModel.isPickupHere
                    ? l10n.taxiPickupCurrent
                    : l10n.taxiPickup,
                hint: viewModel.isLocating
                    ? l10n.taxiMyLocation
                    : l10n.taxiPickupHint,
                controller: from,
                mapTooltip: l10n.taxiSelectPickupOnMap,
                pickingOnMap: pickingPickup,
                onMapTap: () => viewModel.aimAt(TaxiStop.pickup),
                onChanged: (text) => viewModel.type(TaxiStop.pickup, text),
              ),
              Row(
                children: [
                  const SizedBox(width: 18),
                  Container(width: 2, height: 18, color: context.uiBorder),
                  const SizedBox(width: 18),
                  Expanded(child: Divider(color: context.uiBorder, height: 1)),
                  AppIconButton(
                    icon: Icons.swap_vert_rounded,
                    tooltip: l10n.swapLocations,
                    onPressed: viewModel.swap,
                    size: 20,
                  ),
                ],
              ),
              _PointRow(
                key: const ValueKey('taxi-destination'),
                icon: Icons.location_on_rounded,
                iconColor: context.uiDanger,
                label: l10n.taxiDestination,
                hint: l10n.taxiWhereTo,
                controller: to,
                mapTooltip: l10n.taxiSelectDropoffOnMap,
                pickingOnMap: false,
                onMapTap: () => viewModel.aimAt(TaxiStop.destination),
                onChanged: (text) => viewModel.type(TaxiStop.destination, text),
              ),
              const SizedBox(height: 14),
              if (km != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: _InfoChip(
                        icon: Icons.route_rounded,
                        text: l10n.taxiDistanceKm(km.toStringAsFixed(1)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _InfoChip(
                        icon: Icons.timer_outlined,
                        text: taxiDriveTime(l10n, viewModel.driveMinutes!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: _InfoChip(
                      key: const ValueKey('taxi-when'),
                      icon: Icons.event_rounded,
                      text: '${date.formatShortMonthDay(pickupTime)} · '
                          '${date.formatTimeOfDay(TimeOfDay.fromDateTime(pickupTime))}',
                      onTap: onPickTime,
                    ),
                  ),
                  const SizedBox(width: 10),
                  _PassengersChip(
                    count: viewModel.passengers,
                    tooltip: l10n.transferPassengers,
                    onChanged: viewModel.setPassengers,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              AppButton(
                key: const ValueKey('taxi-choose-car'),
                loading: searching,
                onPressed: onFindRides,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.taxiChooseCar),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_rounded, size: 20),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ).animate().fade(duration: 250.ms).slideY(begin: 0.05, end: 0);
  }
}

class _MapHint extends StatelessWidget {
  final String text;
  const _MapHint({required this.text});

  @override
  Widget build(BuildContext context) => AppCard(
        radius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.touch_app_outlined, size: 16, color: context.uiPrimary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: context.uiInk),
              ),
            ),
          ],
        ),
      );
}

class _PointRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String hint;
  final TextEditingController controller;
  final String mapTooltip;
  final bool pickingOnMap;
  final VoidCallback onMapTap;
  final ValueChanged<String> onChanged;

  const _PointRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.hint,
    required this.controller,
    required this.mapTooltip,
    required this.pickingOnMap,
    required this.onMapTap,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(fontSize: 12, color: context.uiMuted)),
                TextField(
                  controller: controller,
                  onChanged: onChanged,
                  textInputAction: TextInputAction.next,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: context.uiInk,
                  ),
                  decoration: InputDecoration(
                    hintText: hint,
                    isDense: true,
                    filled: false,
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ],
            ),
          ),
          AppIconButton(
            icon: pickingOnMap ? Icons.pin_drop_rounded : Icons.map_outlined,
            tooltip: mapTooltip,
            onPressed: onMapTap,
            style: AppIconButtonStyle.tinted,
            size: 20,
          ),
        ],
      );
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  const _InfoChip(
      {super.key, required this.icon, required this.text, this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color:
            context.uiIsDark ? AppColors.darkSurfaceSecondary : context.uiField,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: context.uiPrimary),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: context.uiInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _PassengersChip extends StatelessWidget {
  final int count;
  final String tooltip;
  final ValueChanged<int> onChanged;

  const _PassengersChip({
    required this.count,
    required this.tooltip,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: context.uiIsDark
              ? AppColors.darkSurfaceSecondary
              : context.uiField,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: tooltip,
              onPressed: count > 1 ? () => onChanged(count - 1) : null,
              icon: const Icon(Icons.remove_rounded, size: 18),
            ),
            Icon(Icons.person_outline_rounded,
                size: 17, color: context.uiPrimary),
            const SizedBox(width: 3),
            Text(
              '$count',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: context.uiInk,
              ),
            ),
            IconButton(
              tooltip: tooltip,
              onPressed: count < 12 ? () => onChanged(count + 1) : null,
              icon: const Icon(Icons.add_rounded, size: 18),
            ),
          ],
        ),
      );
}
