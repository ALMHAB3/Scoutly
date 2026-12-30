import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:libyan_payments_for_mypay/libyan_payments_for_mypay.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../core/constants/app_colors.dart';
import '../core/services/api_result.dart';
import '../features/payment/data/payments_repository.dart';
import '../core/api/session.dart';
import '../core/services/kept_payments.dart';
import '../core/utils/money_format.dart';
import '../l10n/app_localizations.dart';
import '../models/payment_session.dart';
import '../models/payment_attempt_receipt.dart';
import '../models/payment_method_option.dart';
import 'app_snackbar.dart';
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
  ///
  /// A payment that did not become a booking is used again for the same
  /// purchase, see [KeptPayments].
  static Future<PaymentAttemptReceipt?> start(
    BuildContext context, {
    required double amountUsd,
    String currencyCode = 'USD',
    required String description,
    required String referenceId,
    int? tripRequestId,
    Widget? methodHeader,
    Widget? methodSummary,
  }) async {
    final kept = KeptPayments.instance..outcomeUnknown = false;
    final key = KeptPayments.keyFor(
      account: Session.instance.user?.email,
      description:
          tripRequestId == null ? description : '$description|$tripRequestId',
      amount: amountUsd,
      currency: currencyCode,
    );
    final openSession = kept.openSession(key);
    if (kept.paidAttempt(key) == null && openSession != null) {
      final earlier = await _confirmedStatus(openSession);
      if (!context.mounted) return null;
      final receipt = earlier.data;
      if (receipt == null) {
        kept.outcomeUnknown = true;
        return null;
      }
      if (receipt.paid && receipt.attemptId != null) {
        kept.paid(key, receipt.attemptId!);
      } else if (receipt.pending && kept.isConfirming(key)) {
        kept.outcomeUnknown = true;
        return null;
      } else {
        kept.closed(key);
      }
    }
    final paidAttempt = kept.paidAttempt(key);
    if (paidAttempt != null) {
      AppSnackbar.info(context, AppLocalizations.of(context).paymentReused);
      return PaymentAttemptReceipt(
          attemptId: paidAttempt, paid: true, status: 'success');
    }

    // When the gateway offers real payment methods, the customer first picks
    // one on "How would you like to pay?"; otherwise the hosted card page
    // opens directly.
    PaymentMethodOption? chosen;
    final methods = await const PaymentsRepository().methods();
    if (!context.mounted) return null;
    if (methods.isNotEmpty) {
      chosen = await PaymentMethodScreen.choose(
        context,
        methods: methods,
        amount: amountUsd,
        currencyCode: currencyCode.toUpperCase(),
        description: description,
        header: methodHeader,
        summary: methodSummary,
      );
      if (chosen == null || !context.mounted) return null;
    }

    final sessionResult = await const PaymentsRepository().open(
      tripRequestId: tripRequestId,
      amount: amountUsd,
      currencyCode: currencyCode,
      description: description,
      reference: referenceId,
      method: chosen?.id,
      isNative: NativePaymentScreen.supported,
    );
    if (!context.mounted) return null;
    final session = sessionResult.data;
    if (session == null) {
      if (sessionResult.errorMessage != null) {
        AppSnackbar.error(context, sessionResult.errorMessage!);
      }
      return null;
    }

    // Real payment, inside the app or on the gateway's hosted page. Only the
    // server's record (settled from the gateway's own answer) counts as paid.
    if (session.flow != PaymentFlow.simulated) {
      kept.opened(key, session.sessionId);
      final finished = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => session.flow == PaymentFlow.native
              ? NativePaymentScreen(session: session)
              : kIsWeb
                  ? HostedPaymentWaitScreen(session: session)
                  : PaymentCheckoutScreen(
                      session: session,
                      amount: session.amount ?? amountUsd,
                      currencyCode: session.currencyCode ?? currencyCode,
                    ),
        ),
      );
      if (!context.mounted) return null;
      var status = await _confirmedStatus(session.sessionId);
      if (session.flow == PaymentFlow.native && finished == true) {
        // MyPay may record the payment a moment after the app shows it.
        for (var retry = 0;
            retry < 4 && status.data?.pending == true;
            retry++) {
          await Future<void>.delayed(const Duration(seconds: 2));
          status = await _confirmedStatus(session.sessionId);
        }
        if (status.data?.paid != true && status.data?.pending != false) {
          kept
            ..confirming(key)
            ..outcomeUnknown = true;
          return null;
        }
        if (!context.mounted) return null;
      }
      final receipt = status.data;
      if (receipt == null) {
        // Not "unpaid": the session stays open for the next attempt.
        kept.outcomeUnknown = true;
        return null;
      }
      if (receipt.paid && receipt.attemptId != null) {
        kept.paid(key, receipt.attemptId!);
      } else if (!receipt.pending) {
        kept.closed(key);
      }
      return receipt.paid ? receipt : null;
    }

    final completedInCheckout = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => PaymentCheckoutScreen(
                session: session,
                amount: amountUsd,
                currencyCode: currencyCode.toUpperCase(),
              )),
    );
    if (completedInCheckout == null || !context.mounted) return null;

    final attempt = await const PaymentsRepository().verify(
      session.sessionId,
      paid: completedInCheckout,
      amount: amountUsd,
      currencyCode: currencyCode,
    );
    final receipt = attempt.data;
    if (receipt?.paid == true && receipt?.attemptId != null) {
      kept.paid(key, receipt!.attemptId!);
    }
    return receipt;
  }

  /// Asks the server for the outcome, again after a moment when the network
  /// drops right after the payment.
  static Future<ApiResult<PaymentAttemptReceipt>> _confirmedStatus(
      String sessionId) async {
    var status = await const PaymentsRepository().status(sessionId);
    for (var retry = 0; retry < 2 && status.isFailure; retry++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      status = await const PaymentsRepository().status(sessionId);
    }
    return status;
  }

  /// Why the last [start] did not end in a payment.
  static String unpaidMessage(AppLocalizations l10n, {String? otherwise}) =>
      KeptPayments.instance.outcomeUnknown
          ? l10n.paymentUnconfirmed
          : otherwise ?? l10n.paymentFailedMessage;

  /// The booking failure, telling a customer who paid that they will not be
  /// charged again.
  static String bookingFailedMessage(
    AppLocalizations l10n,
    String? error, {
    required int? attemptId,
  }) {
    final message = error ?? l10n.genericError;
    return attemptId != null && KeptPayments.instance.holds(attemptId)
        ? '$message\n${l10n.paymentKept}'
        : message;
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
    _isMock = widget.session.flow == PaymentFlow.simulated;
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
                  Icon(Icons.credit_card_rounded,
                      size: 56, color: context.uiPrimary),
                  const SizedBox(height: 16),
                  Text(l10n.mockPaymentNotice,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.uiMuted)),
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
                    child: ScoutlyLoadingIndicator(),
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

/// MyPay's checkout inside the app. Pops with true when the customer finished
/// paying, as far as the app can see: only the server knows whether they paid.
class NativePaymentScreen extends StatefulWidget {
  final PaymentSession session;

  const NativePaymentScreen({super.key, required this.session});

  /// MyPay's package runs on phones only.
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @visibleForTesting
  static Future<MyPayCheckoutResult> Function(BuildContext, PaymentSession)
      presenter = present;

  static Future<MyPayCheckoutResult> present(
      BuildContext context, PaymentSession session) {
    final native = session.native!;
    final locale = Localizations.localeOf(context);
    return MyPayCheckout.present(
      context: context,
      sessionId: native.sessionId,
      sessionToken: native.sessionToken,
      environment: native.sandbox
          ? MyPayEnvironment.sandbox
          : MyPayEnvironment.production,
      gatewayAlias: native.gateway,
      locale: locale,
      strings: _strings(locale.languageCode == 'ar'),
      theme: MyPayCheckoutTheme(
        primaryColor: AppColors.primary,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        textColor: context.uiInk,
        errorColor: context.uiDanger,
        successColor: context.uiSuccess,
        fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
      ),
    );
  }

  /// The package's texts, except its note to developers about webhooks.
  static MyPayCheckoutStrings _strings(bool arabic) {
    final s = arabic ? MyPayCheckoutStrings.ar : const MyPayCheckoutStrings();
    return MyPayCheckoutStrings(
      title: s.title,
      payButton: s.payButton,
      cancelButton: s.cancelButton,
      otpHint: s.otpHint,
      mobileHint: s.mobileHint,
      birthYearHint: s.birthYearHint,
      cardNumberHint: s.cardNumberHint,
      identityHint: s.identityHint,
      resendOtp: s.resendOtp,
      successTitle: s.successTitle,
      failedTitle: s.failedTitle,
      poweredBy: s.poweredBy,
      bankingCardNumberHint: s.bankingCardNumberHint,
      bankingCardHolderHint: s.bankingCardHolderHint,
      bankingCardExpiryHint: s.bankingCardExpiryHint,
      bankingCardInvalidError: s.bankingCardInvalidError,
      threeDsTitle: s.threeDsTitle,
      continueThreeDs: s.continueThreeDs,
      confirmBackend: arabic
          ? 'نؤكد الدفع مع MyPay قبل إتمام الحجز.'
          : 'We confirm the payment with MyPay before booking.',
    );
  }

  @override
  State<NativePaymentScreen> createState() => _NativePaymentScreenState();
}

class _NativePaymentScreenState extends State<NativePaymentScreen>
    with NoScreenshotMixin {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pay());
  }

  Future<void> _pay() async {
    if (!mounted) return;
    final result = await NativePaymentScreen.presenter(context, widget.session);
    if (!mounted) return;
    Navigator.pop(
      context,
      switch (result.status) {
        MyPaySessionStatus.cancelled ||
        MyPaySessionStatus.failed ||
        MyPaySessionStatus.expired =>
          false,
        _ => true,
      },
    );
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: ScoutlyLoadingIndicator()));
}

/// On the web the gateway's card page opens in a new browser tab (it can't
/// be embedded). This screen waits for the server to record the outcome and
/// pops with true once the payment is confirmed.
class HostedPaymentWaitScreen extends StatefulWidget {
  final PaymentSession session;

  /// How often the server is asked for the outcome.
  final Duration pollEvery;

  const HostedPaymentWaitScreen({
    super.key,
    required this.session,
    this.pollEvery = const Duration(seconds: 3),
  });

  @override
  State<HostedPaymentWaitScreen> createState() =>
      _HostedPaymentWaitScreenState();
}

class _HostedPaymentWaitScreenState extends State<HostedPaymentWaitScreen> {
  Timer? _timer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _openPage();
    _timer = Timer.periodic(widget.pollEvery, (_) => _check(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _openPage() => launchUrl(
        Uri.parse(widget.session.checkoutUrl),
        webOnlyWindowName: '_blank',
      );

  Future<void> _check({required bool silent}) async {
    if (_checking) return;
    _checking = true;
    final result =
        await const PaymentsRepository().status(widget.session.sessionId);
    _checking = false;
    if (!mounted) return;
    final receipt = result.data;
    if (receipt != null && !receipt.pending) {
      Navigator.pop(context, receipt.paid);
    } else if (!silent) {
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
                    onPressed: () => _check(silent: false),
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
