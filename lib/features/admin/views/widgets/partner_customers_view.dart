import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/admin_dashboard_model.dart';
import 'partner_panel.dart';

class PartnerCustomersView extends StatelessWidget {
  const PartnerCustomersView({
    super.key,
    required this.customers,
    required this.isWide,
  });

  final List<AdminCustomer> customers;
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (customers.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PartnerHeading(l10n.partnerCustomers),
          const SizedBox(height: 14),
          PartnerEmptyPanel(l10n.partnerNoCustomers),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PartnerHeading(l10n.partnerCustomerDetails),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, constraints) {
          final columns = isWide ? 2 : 1;
          final width = (constraints.maxWidth - (columns - 1) * 14) / columns;
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: customers
                .map((customer) => SizedBox(
                      width: width,
                      child: PartnerPanel(
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: context.uiTint,
                              child: Text(customer.name.isEmpty
                                  ? '?'
                                  : customer.name[0].toUpperCase()),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(customer.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  if (customer.email.isNotEmpty)
                                    Text(customer.email),
                                  if (customer.phone.isNotEmpty)
                                    Text(customer.phone,
                                        textDirection: TextDirection.ltr),
                                ],
                              ),
                            ),
                            Text('${customer.reservationCount}',
                                style: TextStyle(
                                    color: context.uiPrimary,
                                    fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ))
                .toList(),
          );
        }),
      ],
    );
  }
}
