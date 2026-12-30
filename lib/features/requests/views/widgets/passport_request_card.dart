import 'package:flutter/material.dart';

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
        (l10n.visaNationality, request.nationality),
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
