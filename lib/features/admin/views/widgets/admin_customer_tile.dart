import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../global_widgets/ui/ui.dart';
import '../../../../models/admin_dashboard_model.dart';

class AdminCustomerTile extends StatelessWidget {
  final AdminCustomer customer;

  const AdminCustomerTile({super.key, required this.customer});

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final joined = customer.joinedAt == null
        ? '—'
        : DateFormat.yMMMd(locale).format(customer.joinedAt!.toLocal());
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: context.uiBorder,
          ),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: context.uiTint,
            child: Text(
              customer.name.isEmpty ? '?' : customer.name[0].toUpperCase(),
              style: TextStyle(
                  color: context.uiPrimary, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(customer.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(customer.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
                if (customer.phone.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(customer.phone,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 12)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(joined,
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              Text('${customer.reservationCount}',
                  style: TextStyle(
                      fontSize: 12,
                      color: context.uiPrimary,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }
}
