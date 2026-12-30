import 'package:flutter/material.dart';

import '../../../global_widgets/booking_confirmed_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/hotel_model.dart';
import '../../../models/hotel_search.dart';
import 'hotel_labels.dart';
import 'widgets/hotel_widgets.dart';

/// "Booking Confirmed!": booking ID, the hotel and the stay, and next steps.
class HotelBookingConfirmedScreen extends StatelessWidget {
  const HotelBookingConfirmedScreen({
    super.key,
    required this.hotel,
    required this.params,
    required this.reference,
    required this.paidText,
  });

  final HotelModel hotel;
  final HotelSearchParams params;
  final String reference;
  final String paidText;

  @override
  Widget build(BuildContext context) {
    final labels = HotelLabels(AppLocalizations.of(context));
    return BookingConfirmedView(
      title: labels.bookingConfirmed,
      subtitle: labels.allSet,
      bookingIdLabel: labels.bookingId,
      copyTooltip: labels.copy,
      copiedMessage: labels.copied,
      viewDetailsLabel: labels.viewBookingDetails,
      okLabel: labels.ok,
      reference: reference,
      name: hotel.name,
      photo: HotelPhoto(
        hotel: hotel,
        height: 70,
        borderRadius: BorderRadius.circular(12),
      ),
      lines: [
        (
          Icons.calendar_today_outlined,
          '${labels.dayMonth(params.checkIn)} – '
              '${labels.shortDate(params.checkOut)}',
        ),
        (
          Icons.bed_rounded,
          labels.stay(params.nights, params.rooms, params.guests),
        ),
        if (hotel.address.isNotEmpty)
          (Icons.location_on_outlined, hotel.address),
        (Icons.payments_outlined, paidText),
      ],
      provider: HotelProviderLine(hotel: hotel, labels: labels),
    );
  }
}
