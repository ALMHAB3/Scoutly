import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/price_format.dart';
import '../../../global_widgets/app_network_image.dart';
import '../../../global_widgets/booking_confirmed_view.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/transfer_model.dart';
import '../../car_rental/views/car_labels.dart';
import 'taxi_ride_screen.dart';
import 'widgets/taxi_ride_status_card.dart';

/// "Booking Confirmed!" for a taxi ride (same screen as car and hotel).
class TaxiBookingConfirmedScreen extends StatelessWidget {
  final TransferModel ride;
  final String reference;
  final int passengers;

  const TaxiBookingConfirmedScreen({
    super.key,
    required this.ride,
    required this.reference,
    required this.passengers,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = CarLabels(l10n);
    final date = MaterialLocalizations.of(context);
    return BookingConfirmedView(
      title: labels.bookingConfirmed,
      subtitle: l10n.taxiConfirmedSubtitle,
      bookingIdLabel: labels.bookingId,
      copyTooltip: labels.copy,
      copiedMessage: labels.copied,
      viewDetailsLabel: labels.viewBookingDetails,
      okLabel: labels.ok,
      reference: reference,
      name: ride.vehicleName,
      photo: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 70,
          child: AppNetworkImage(
            url: ride.vehicleImageUrl,
            fallbackIcon: Icons.local_taxi_rounded,
            fallbackGradient: AppColors.destinationGradients[0],
          ),
        ),
      ),
      lines: [
        (
          Icons.calendar_today_outlined,
          '${date.formatMediumDate(ride.pickupTime ?? DateTime.now())} · '
              '${date.formatTimeOfDay(TimeOfDay.fromDateTime(ride.pickupTime ?? DateTime.now()))}',
        ),
        (
          Icons.location_on_outlined,
          '${ride.pickupLocation} → ${ride.dropoffLocation}',
        ),
        (
          Icons.person_outline_rounded,
          l10n.transferPassengersCount(passengers)
        ),
        (Icons.payments_outlined, formatPrice(context, ride.priceUSD)),
      ],
      provider: AppIconLabel(
        icon: Icons.storefront_rounded,
        text: ride.partnerName ?? ride.providerName,
        color: context.uiPrimary,
      ),
      extra: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TaxiRideStatusCard(ride: ride),
          const SizedBox(height: 10),
          AppButton.icon(
            key: const ValueKey('open-taxi-ride'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => TaxiRideScreen(ride: ride)),
            ),
            icon: const Icon(Icons.map_outlined, size: 16),
            label: Text(l10n.taxiRideDetails),
          ),
        ],
      ),
    );
  }
}
