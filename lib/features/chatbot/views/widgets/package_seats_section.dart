import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../flight_booking/views/widgets/flight_seat_map_view.dart';
import '../../../flight_booking/views/widgets/flight_seat_widgets.dart';
import '../../view_models/package_checkout_view_model.dart';
import 'package_form_fields.dart';

/// The seats of one flight of the package.
class PackageSeatsSection extends StatelessWidget {
  const PackageSeatsSection({
    super.key,
    required this.flight,
    required this.viewModel,
  });

  final PackageFlight flight;
  final PackageCheckoutViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final details = flight.item.details;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PackageHeading(l10n.packageSeatsFor(
            '${details['origin_code']} → ${details['destination_code']}')),
        Text(l10n.packageSeatsHint(flight.item.passengers),
            style: TextStyle(color: context.uiMuted, fontSize: 12)),
        const SizedBox(height: 8),
        ..._seats(l10n),
      ],
    );
  }

  List<Widget> _seats(AppLocalizations l10n) {
    final map = flight.map;
    if (flight.hasFailed) {
      return [
        Center(child: Text(l10n.packageSeatMapFailed)),
        AppButton(
          onPressed: () => viewModel.loadSeats(flight),
          variant: AppButtonVariant.secondary,
          child: Text(l10n.retry),
        ),
      ];
    }
    if (map == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: ScoutlyLoadingIndicator()),
        ),
      ];
    }
    return [
      FlightSeatMapView(
        key: ValueKey('package-seat-map-${flight.id}'),
        rows: [for (final cabin in map.cabins) ...cabin.rows],
        seatLetters: map.seatLetters,
        extraLegroomRows: map.extraLegroomRows,
        occupiedSeats: map.occupiedSeats,
        selectedSeats: flight.seats,
        enabled: !viewModel.isPaying,
        onSeatTap: (seat) => viewModel.tapSeat(flight, seat),
      ),
      const SizedBox(height: 10),
      const FlightSeatLegend(),
    ];
  }
}
