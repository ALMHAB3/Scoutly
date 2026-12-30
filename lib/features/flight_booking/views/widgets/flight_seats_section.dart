import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/flight_details_view_model.dart';
import '../flight_labels.dart';
import 'flight_seat_map_view.dart';
import 'flight_seat_widgets.dart';

/// A seat for each traveler on the plan of the plane.
class FlightSeatsSection extends StatelessWidget {
  const FlightSeatsSection(this.details, {super.key});

  final FlightDetailsViewModel details;

  @override
  Widget build(BuildContext context) {
    final labels = CheckoutLabels(AppLocalizations.of(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(labels.chooseSeats,
            style: TextStyle(
                color: context.uiInk,
                fontSize: 22,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        // At the top, so that it is visible right after scrolling here.
        if (details.isSeatMissing)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              details.hasSeatError
                  ? labels.seatNotAvailable
                  : labels.seatsMissing,
              key: const ValueKey('seat-error'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (details.hasSeatError)
          FlightSeatErrorPanel(
            message:
                '${labels.seatNotAvailable}\n${labels.seatNotAvailableBody}',
            retrying: details.isRefreshing,
            onRetry: details.loadSeats,
          )
        else if (details.cabin == null)
          const FlightSeatMapSkeleton()
        else
          ..._plan(context, labels),
      ],
    );
  }

  List<Widget> _plan(BuildContext context, CheckoutLabels labels) {
    final map = details.seatMap!, cabin = details.cabin!;
    final seated = details.seated;
    final active = details.activeSeat;
    final seatNumbers = {
      for (final (index, traveler) in seated.indexed)
        if (traveler.details.seat case final seat?) seat: index + 1,
    };
    return [
      if (seated.length > 1) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (index, traveler) in seated.indexed)
              _TravelerSeatChip(
                label: '${index + 1}. ${labels.typeLabel(traveler.type)}',
                seat: traveler.details.seat,
                selected: index == active,
                onTap: () => details.chooseSeatFor(index),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
      Text(
        labels.chooseSeatFor(labels.travellerOfType(
            details.travelers.indexOf(seated[active]),
            labels.typeLabel(seated[active].type))),
        style: TextStyle(color: context.uiMuted, fontSize: 12),
      ),
      const SizedBox(height: 10),
      if (map.cabins.length > 1) ...[
        FlightCabinSelector(
          cabin: cabin,
          cabins: map.cabins,
          selectedCabinId: cabin.id,
          enabled: !details.isSubmitting && !details.isRefreshing,
          onCabinSelected: details.selectCabin,
        ),
        const SizedBox(height: 12),
      ],
      if (details.isRefreshing)
        const SizedBox(
          height: 42,
          child: Center(
            child: ScoutlyLoadingIndicator(width: 84, height: 38),
          ),
        ),
      FlightSeatMapView(
        rows: cabin.rows,
        seatLetters: map.seatLetters,
        extraLegroomRows: map.extraLegroomRows,
        occupiedSeats: details.takenSeats,
        selectedSeats: seatNumbers.keys.toSet(),
        seatNumbers: seatNumbers,
        showPassengerNumbers: seated.length > 1,
        enabled: !details.isSubmitting && !details.isLoading,
        onSeatTap: (seat) {
          if (details.tapSeat(seat)) HapticFeedback.selectionClick();
        },
      ),
      const SizedBox(height: 14),
      const FlightSeatLegend(),
    ];
  }
}

class _TravelerSeatChip extends StatelessWidget {
  final String label;
  final String? seat;
  final bool selected;
  final VoidCallback onTap;

  const _TravelerSeatChip({
    required this.label,
    required this.seat,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : context.uiSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: selected ? AppColors.primary : context.uiBorder),
          ),
          child: Text(
            '$label · ${seat ?? '—'}',
            style: TextStyle(
              color: selected ? AppColors.white : context.uiMuted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
}
