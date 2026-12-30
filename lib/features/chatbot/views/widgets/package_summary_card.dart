import 'package:flutter/material.dart';

import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/package_checkout_view_model.dart';
import '../package_labels.dart';

/// The services of the package with their prices and what is paid for all.
class PackageSummaryCard extends StatelessWidget {
  const PackageSummaryCard({super.key, required this.viewModel});

  final PackageCheckoutViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final package = viewModel.proposal;
    return AppCard(
      child: Column(
        children: [
          for (final item in package.items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(packageIcon(item.type), color: context.uiPrimary),
              title: Text(packageLabel(l10n, item.type),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(item.summary),
              trailing: Text(item.price == null
                  ? l10n.packagePriceByPartner
                  : formatPrice(context, item.price!, from: package.currency)),
            ),
          if (viewModel.seatFees > 0)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.event_seat_rounded, color: context.uiPrimary),
              title: Text(l10n.packageSeatFees),
              trailing: Text(formatPrice(context, viewModel.seatFees)),
            ),
          const Divider(),
          Row(
            children: [
              Text(l10n.packageTotal,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const Spacer(),
              Text(formatPrice(context, viewModel.total),
                  key: const ValueKey('package-checkout-total'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16)),
            ],
          ),
        ],
      ),
    );
  }
}
