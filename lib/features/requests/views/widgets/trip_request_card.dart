import 'package:flutter/material.dart';

import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/customer_request.dart';
import 'request_widgets.dart';

class TripRequestCard extends StatelessWidget {
  const TripRequestCard({super.key, required this.request, this.actions});

  final TripRequest request;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return RequestCard(
      title: request.displayTitle(Localizations.localeOf(context).languageCode),
      request: request,
      details: [
        (
          l10n.requestCustomer,
          [request.customerName, request.customerEmail]
              .where((text) => text.isNotEmpty)
              .join(' · ')
        ),
        (
          l10n.passportTitle,
          switch (request.passportStatus) {
            'none' => l10n.requestPassportNone,
            'pending' => l10n.visaStatusPending,
            'approved' => l10n.visaStatusApproved,
            'rejected' => l10n.visaStatusRejected,
            _ => '',
          }
        ),
        (
          l10n.tripRequestStart,
          '${requestDate(context, request.startDate)} · '
              '${l10n.hotelNightsSummary(request.durationNights)}'
        ),
        (l10n.tripRequestTravelers, '${request.travelers}'),
        (l10n.tripRequestTotal, formatPrice(context, request.total)),
        (
          l10n.taxiPaidLabel,
          request.isPaid
              ? formatCurrencyAmount(request.paidAmount, request.paidCurrency,
                  locale: Localizations.localeOf(context).languageCode)
              : ''
        ),
        // Kept left to right inside Arabic text.
        (l10n.visaPhone, '\u2066${request.phone}\u2069'),
        (l10n.tripRequestNoteLabel, request.note),
      ],
      actions: actions,
    );
  }
}
