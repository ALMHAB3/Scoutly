import 'package:flutter/material.dart';

import '../../../../core/constants/passport_countries.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/customer_request.dart';
import 'request_widgets.dart';

class PassportRequestCard extends StatelessWidget {
  const PassportRequestCard({super.key, required this.request, this.actions});

  final PassportRequest request;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final expired =
        request.passportExpiry?.isBefore(DateUtils.dateOnly(DateTime.now())) ??
            false;
    return RequestCard(
      title: request.fullName,
      request: request,
      details: [
        (
          l10n.requestCustomer,
          [request.customerName, request.customerEmail]
              .where((text) => text.isNotEmpty)
              .join(' · ')
        ),
        (
          l10n.visaPhone,
          // Kept left to right inside Arabic text.
          request.customerPhone.isEmpty
              ? ''
              : '\u2066${request.customerPhone}\u2069'
        ),
        (
          l10n.visaNationality,
          nationalityLabel(request.nationality,
              isArabic: l10n.localeName.startsWith('ar'))
        ),
        (l10n.visaPassportNumber, request.passportNumber),
        (l10n.visaDateOfBirth, requestDate(context, request.dateOfBirth)),
        (
          l10n.visaPassportExpiry,
          requestDate(context, request.passportExpiry) +
              (expired ? ' (${l10n.passportExpiredMark})' : '')
        ),
      ],
      actions: actions,
    );
  }
}
