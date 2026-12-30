import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/security/no_screenshot_mixin.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/payment_session.dart';

/// The payment page of the gateway. Pops with whether the customer paid, as
/// the page says; only the server knows.
class HostedPaymentScreen extends StatefulWidget {
  const HostedPaymentScreen({super.key, required this.session});

  final PaymentSession session;

  @override
  State<HostedPaymentScreen> createState() => _HostedPaymentScreenState();
}

class _HostedPaymentScreenState extends State<HostedPaymentScreen>
    with NoScreenshotMixin {
  late final WebViewController _page = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(onNavigationRequest: _follow))
    ..loadRequest(Uri.parse(widget.session.checkoutUrl));

  NavigationDecision _follow(NavigationRequest request) {
    final isPaid = PaymentSession.outcomeOf(request.url);
    if (isPaid == null) return NavigationDecision.navigate;
    Navigator.pop(context, isPaid);
    return NavigationDecision.prevent;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).paymentTitle)),
        body: WebViewWidget(controller: _page),
      );
}
