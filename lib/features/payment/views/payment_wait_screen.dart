import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/payment_session.dart';
import '../view_models/payment_wait_view_model.dart';

/// On the web the page of the gateway opens in a new tab, because it cannot
/// be embedded. This screen waits until the server knows the outcome and
/// pops with whether the customer paid.
class PaymentWaitScreen extends StatefulWidget {
  const PaymentWaitScreen({super.key, required this.session, this.create});

  final PaymentSession session;

  /// Tests can pass another view model.
  final PaymentWaitViewModel Function()? create;

  @override
  State<PaymentWaitScreen> createState() => _PaymentWaitScreenState();
}

class _PaymentWaitScreenState extends State<PaymentWaitScreen> {
  late final PaymentWaitViewModel _viewModel =
      widget.create?.call() ?? PaymentWaitViewModel(widget.session.sessionId);

  @override
  void initState() {
    super.initState();
    _openPage();
    _viewModel.addListener(_close);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _close() => Navigator.pop(context, _viewModel.isPaid);

  Future<void> _openPage() => launchUrl(
        Uri.parse(widget.session.checkoutUrl),
        webOnlyWindowName: '_blank',
      );

  Future<void> _check() async {
    final isOpen = await _viewModel.check();
    if (isOpen && mounted) {
      AppSnackbar.info(
          context, AppLocalizations.of(context).paymentNotConfirmedYet);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.paymentTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ScoutlyLoadingIndicator(),
                const SizedBox(height: 24),
                Text(l10n.paymentWaitingTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 18)),
                const SizedBox(height: 8),
                Text(l10n.paymentWaitingBody,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.uiMuted)),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    onPressed: _check,
                    child: Text(l10n.paymentCheckAgain),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    onPressed: _openPage,
                    variant: AppButtonVariant.secondary,
                    child: Text(l10n.paymentOpenPageAgain),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
