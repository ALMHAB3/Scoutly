import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/partner_dashboard_model.dart';
import '../../view_models/transfer_driver_view_model.dart';
import 'partner_panel.dart';
import 'transfer_driver_sheet.dart';

/// One booking of the partner; a taxi ride can get its driver here.
class PartnerReservationTile extends StatelessWidget {
  const PartnerReservationTile({super.key, required this.reservation});

  final PartnerReservation reservation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final item = reservation;
    final date = item.reservationDate == null
        ? ''
        : DateFormat.yMMMd(Localizations.localeOf(context).toString())
            .format(item.reservationDate!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PartnerPanel(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
                backgroundColor: context.uiTint,
                child:
                    Icon(Icons.book_online_outlined, color: context.uiPrimary)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('${item.customerName} · $date'),
                  if (item.customerEmail.isNotEmpty ||
                      item.customerPhone.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      [item.customerEmail, item.customerPhone]
                          .where((value) => value.isNotEmpty)
                          .join(' · '),
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                CurrencyAmountText(
                    amount: item.amount,
                    decimalDigits: 2,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 5),
                Text(item.status,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12)),
                if (rideWithoutEnd(item) case final ride?) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    key: ValueKey('assign-driver-${item.id}'),
                    onPressed: () => TransferDriverSheet.show(context, ride),
                    icon: const Icon(Icons.badge_outlined, size: 16),
                    label: Text(l10n.partnerAssignDriver),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
