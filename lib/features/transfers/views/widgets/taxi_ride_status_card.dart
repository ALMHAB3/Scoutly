import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/mvvm/view_model_builder.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/transfer_model.dart';
import '../../view_models/taxi_ride_view_model.dart';
import 'initials.dart';

/// Ride status message ("Ride scheduled", "Pickup soon", ...) with a
/// countdown to pickup, the driver/company and the car. No live tracking,
/// no call: only what the booking really holds.
class TaxiRideStatusCard extends StatelessWidget {
  const TaxiRideStatusCard(
      {super.key, required this.ride, this.create = TaxiRideViewModel.new});

  final TransferModel ride;
  final TaxiRideViewModel Function(TransferModel ride) create;

  @override
  Widget build(BuildContext context) => ViewModelBuilder(
      key: ObjectKey(ride), create: () => create(ride), builder: _card);

  Widget _card(BuildContext context, TaxiRideViewModel viewModel) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final time =
        material.formatTimeOfDay(TimeOfDay.fromDateTime(viewModel.pickupAt));
    final who = ride.driverName ?? ride.partnerName ?? ride.providerName;
    final car =
        ride.vehicleName.isNotEmpty ? ride.vehicleName : ride.vehicleType;

    final (title, subtitle) = switch (viewModel.phase) {
      TaxiRidePhase.scheduled => (
          l10n.taxiStatusScheduled,
          l10n.taxiStatusScheduledSub(who, ride.pickupLocation),
        ),
      TaxiRidePhase.soon => (
          l10n.taxiStatusSoon,
          l10n.taxiStatusSoonSub(who, time),
        ),
      TaxiRidePhase.onRide => (
          l10n.taxiStatusOnRide,
          l10n.taxiStatusOnRideSub(ride.dropoffLocation),
        ),
      TaxiRidePhase.finished => (
          l10n.taxiStatusFinished,
          l10n.taxiStatusFinishedSub(who),
        ),
    };

    final countdown = viewModel.countdown;

    return AppCard(
      key: const ValueKey('taxi-ride-status'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.uiInk,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12.5, color: context.uiMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                constraints: const BoxConstraints(minWidth: 52),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: countdown == null
                    ? Icon(
                        viewModel.phase == TaxiRidePhase.onRide
                            ? Icons.local_taxi_rounded
                            : Icons.check_rounded,
                        color: AppColors.white,
                        size: 24,
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${countdown.left}',
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 18,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            switch (countdown.unit) {
                              TaxiUnit.days => l10n.taxiUnitDays,
                              TaxiUnit.hours => l10n.taxiUnitHours,
                              TaxiUnit.minutes => l10n.taxiUnitMinutes,
                            },
                            style: const TextStyle(
                              color: AppColors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _ProgressTrack(progress: viewModel.progress),
          const SizedBox(height: 16),
          Row(
            children: [
              InitialsAvatar(name: who),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      who,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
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
                            style:
                                TextStyle(fontSize: 12, color: context.uiMuted),
                          ),
                        ],
                        Flexible(
                          child: Text(
                            car,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(fontSize: 12, color: context.uiMuted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 84,
                  height: 50,
                  child: AppNetworkImage(
                    url: ride.vehicleImageUrl,
                    fallbackIcon: Icons.local_taxi_rounded,
                    fallbackGradient: AppColors.destinationGradients[0],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppIconLabel(
                  icon: Icons.schedule_rounded,
                  text: l10n.taxiPickupAt(
                    material.formatShortMonthDay(viewModel.pickupAt),
                    time,
                  ),
                  color: context.uiMuted,
                ),
              ),
              CurrencyAmountText(
                amount: ride.priceUSD,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: context.uiInk,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProgressTrack extends StatelessWidget {
  final double progress;
  const _ProgressTrack({required this.progress});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          const dot = 22.0;
          final width = constraints.maxWidth;
          final x = (width - dot) * progress;
          return SizedBox(
            height: dot,
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.uiBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Container(
                  width: x + dot / 2,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                PositionedDirectional(
                  start: x,
                  child: Container(
                    width: dot,
                    height: dot,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.white, width: 2),
                    ),
                    child: const Icon(Icons.local_taxi_rounded,
                        size: 12, color: AppColors.white),
                  ),
                ),
              ],
            ),
          );
        },
      );
}
