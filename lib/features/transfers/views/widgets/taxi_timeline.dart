import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/taxi_ride_view_model.dart';

/// Booked → driver assigned → pickup → drop-off, with the times the booking
/// holds. Drop-off is the pickup time plus the booked duration.
class TaxiTimeline extends StatelessWidget {
  final TaxiRideViewModel viewModel;
  const TaxiTimeline({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final ride = viewModel.ride;
    String time(DateTime value) =>
        material.formatTimeOfDay(TimeOfDay.fromDateTime(value));
    final steps = [
      (l10n.taxiTimelineBooked, null, true),
      (
        l10n.taxiTimelineDriver,
        ride.hasDriver ? ride.driverName!.trim() : l10n.taxiTimelineWaiting,
        ride.hasDriver,
      ),
      (
        '${l10n.transferPickupLabel} · ${time(viewModel.pickupAt)}',
        ride.pickupLocation,
        viewModel.isPickedUp,
      ),
      (
        '${l10n.transferDropoffLabel} · ${time(viewModel.dropoffAt)}',
        ride.dropoffLocation,
        viewModel.phase == TaxiRidePhase.finished,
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
