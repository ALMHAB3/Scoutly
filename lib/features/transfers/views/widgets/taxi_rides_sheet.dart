import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/transfer_model.dart';
import '../../view_models/taxi_rides_view_model.dart';
import 'taxi_ride_offer.dart';

/// The second step: the rides partners offer for the route.
class TaxiRidesSheet extends StatelessWidget {
  const TaxiRidesSheet(
      {super.key, required this.viewModel, required this.onBook});

  final TaxiRidesViewModel viewModel;
  final ValueChanged<TransferModel> onBook;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rides = viewModel.rides;
    final bookingId = viewModel.bookingId;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.66,
      ),
      child: AppCard(
        radius: 24,
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.taxiChooseRideTitle,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: context.uiInk,
                          ),
                        ),
                        if (rides.isNotEmpty)
                          Text(
                            l10n.taxiRidesCount(rides.length),
                            style: TextStyle(
                                fontSize: 12.5, color: context.uiMuted),
                          ),
                      ],
                    ),
                  ),
                  AppButton(
                    variant: AppButtonVariant.text,
                    onPressed: viewModel.hide,
                    child: Text(l10n.taxiChangeRoute),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                children: rides.isEmpty
                    ? [
                        AppEmptyState(
                          icon: Icons.local_taxi_rounded,
                          title: l10n.transferNoSuitableRides,
                        )
                      ]
                    : [
                        for (final (i, ride) in rides.indexed)
                          TaxiRideOffer(
                            ride: ride,
                            passengers: viewModel.passengers,
                            booking: bookingId == ride.id,
                            enabled: bookingId == null,
                            onBook: () => onBook(ride),
                          )
                              .animate(delay: (70 * i).ms)
                              .fade()
                              .slideY(begin: 0.06, end: 0),
                      ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
