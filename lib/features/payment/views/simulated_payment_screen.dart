import 'package:flutter/material.dart';

import '../../../core/security/no_screenshot_mixin.dart';
import '../../../core/utils/money_format.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';

/// Stands in for the gateway while the server only simulates payments. Pops
/// with the outcome the customer picks.
class SimulatedPaymentScreen extends StatefulWidget {
  const SimulatedPaymentScreen({
    super.key,
    required this.amount,
    required this.currencyCode,
  });

  final double amount;
  final String currencyCode;

  @override
  State<SimulatedPaymentScreen> createState() => _SimulatedPaymentScreenState();
}

class _SimulatedPaymentScreenState extends State<SimulatedPaymentScreen>
    with NoScreenshotMixin {
  bool _isPaying = false;

  Future<void> _pay({required bool succeeds}) async {
    setState(() => _isPaying = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) Navigator.pop(context, succeeds);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final amount = formatBookingCurrencyAmount(
      widget.amount,
      widget.currencyCode,
      locale: Localizations.localeOf(context).languageCode,
    );
    return Scaffold(
      appBar: AppBar(title: Text(l10n.paymentTitle)),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.credit_card_rounded,
                    size: 56, color: context.uiPrimary),
                const SizedBox(height: 16),
                Text(l10n.mockPaymentNotice,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.uiMuted)),
                const SizedBox(height: 12),
                Text(
                  '${l10n.flightTotal}: $amount',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    onPressed: _isPaying ? null : () => _pay(succeeds: true),
                    child: Text(l10n.simulateSuccessfulPayment),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    onPressed: _isPaying ? null : () => _pay(succeeds: false),
                    variant: AppButtonVariant.secondary,
                    child: Text(l10n.simulateFailedPayment),
                  ),
                ),
              ],
            ),
          ),
          if (_isPaying)
            Positioned.fill(
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: const Center(child: ScoutlyLoadingIndicator()),
              ),
            ),
        ],
      ),
    );
  }
}
