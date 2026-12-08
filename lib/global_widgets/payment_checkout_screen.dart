import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../core/constants/app_colors.dart';
import '../core/services/api_service.dart';
import '../core/utils/money_format.dart';
import '../l10n/app_localizations.dart';
import '../models/payment_session.dart';
import '../models/payment_attempt_receipt.dart';
import 'payment_method_screen.dart';
import 'ui/ui.dart';
import '../core/security/no_screenshot_mixin.dart';

/// بتفتح صفحة دفع (Hosted Checkout) وترجع true/false حسب نجاح الدفع من
/// عدمه. استخدمها هكذا:
/// ```dart
/// final payment = await PaymentCheckoutScreen.start(context, amountUsd: 120, description: 'حجز فندق', referenceId: bookingRef);
/// if (payment?.paid == true) { ... }
/// ```
class PaymentCheckoutScreen extends StatefulWidget {
  final PaymentSession session;
  final double? amount;
  final String currencyCode;

  const PaymentCheckoutScreen({
    super.key,
    required this.session,
    this.amount,
    this.currencyCode = 'USD',
  });

  /// بيبدأ عملية دفع كاملة: يطلب رابط الدفع من الباك اند، يفتح الشاشة،
  /// ويتحقق من نجاح الدفع فعليًا مع السيرفر قبل ما يرجّع true.
  static Future<PaymentAttemptReceipt?> start(
    BuildContext context, {
    required double amountUsd,
    String currencyCode = 'USD',
    required String description,
    required String referenceId,
    Widget? methodHeader,
    Widget? methodSummary,
  }) async {
    // When the gateway offers real payment methods, the customer first picks
    // one on "How would you like to pay?"; otherwise the hosted card page
    // opens directly.
    String? method;
    final methods = await ApiService.instance.getPaymentMethods();
    if (!context.mounted) return null;
    if (methods.isNotEmpty) {
      final chosen = await PaymentMethodScreen.choose(
        context,
        methods: methods,
        amount: amountUsd,
        currencyCode: currencyCode.toUpperCase(),
        description: description,
        header: methodHeader,
        summary: methodSummary,
      );
      if (chosen == null || !context.mounted) return null;
      method = chosen.id;
    }

    final sessionResult = await ApiService.instance.createPaymentCheckout(
      amountUsd: amountUsd,
      currencyCode: currencyCode,
      description: description,
      referenceId: referenceId,
      paymentMethod: method,
    );
    if (sessionResult.data == null || !context.mounted) return null;

    final completedInCheckout = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => PaymentCheckoutScreen(
                session: sessionResult.data!,
                amount: amountUsd,
                currencyCode: currencyCode.toUpperCase(),
              )),
    );
    if (completedInCheckout == null || !context.mounted) return null;

    final attempt = await ApiService.instance.verifyPayment(
      sessionResult.data!.sessionId,
      paid: completedInCheckout,
      amount: amountUsd,
      currencyCode: currencyCode,
    );
    if (attempt.isFailure) return null;
    return attempt.data;
  }

  @override
  State<PaymentCheckoutScreen> createState() => _PaymentCheckoutScreenState();
}

class _PaymentCheckoutScreenState extends State<PaymentCheckoutScreen>
    with NoScreenshotMixin {
  late final WebViewController _webController;
  bool _isMock = false;
  bool _mockLoading = false;

  @override
  void initState() {
    super.initState();
    _isMock = widget.session.checkoutUrl.startsWith('mock://');
    if (!_isMock) {
      _webController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
            NavigationDelegate(onNavigationRequest: _onNavigation))
        ..loadRequest(Uri.parse(widget.session.checkoutUrl));
    }
  }

  NavigationDecision _onNavigation(NavigationRequest request) {
    // الباك اند لازم يوجّه المتصفح لروابط زي دي بعد الدفع، حسب ما بيتفق
    // عليه مع بوابة الدفع (HyperPay/PayTabs بترجع لـ return_url محدد).
    if (request.url.contains('/payments/success')) {
      Navigator.pop(context, true);
      return NavigationDecision.prevent;
    }
    if (request.url.contains('/payments/cancel')) {
      Navigator.pop(context, false);
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  Future<void> _mockPay(bool success) async {
    if (_mockLoading) return;
    setState(() => _mockLoading = true);
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    Navigator.pop(context, success);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_isMock) {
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
                  const Icon(Icons.credit_card_rounded,
                      size: 56, color: AppColors.primary),
                  const SizedBox(height: 16),
                  Text(l10n.mockPaymentNotice,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary)),
                  if (widget.amount != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      '${l10n.flightTotal}: ${formatBookingCurrencyAmount(
                        widget.amount!,
                        widget.currencyCode,
                        locale: Localizations.localeOf(context).languageCode,
                      )}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: AppButton(
                      onPressed: _mockLoading ? null : () => _mockPay(true),
                      child: Text(l10n.simulateSuccessfulPayment),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: AppButton(
                      onPressed: _mockLoading ? null : () => _mockPay(false),
                      child: Text(l10n.simulateFailedPayment),
                      variant: AppButtonVariant.secondary,
                    ),
                  ),
                ],
              ),
            ),
            if (_mockLoading)
              Positioned.fill(
                child: ColoredBox(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  child: const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.paymentTitle)),
      body: WebViewWidget(controller: _webController),
    );
  }
}
