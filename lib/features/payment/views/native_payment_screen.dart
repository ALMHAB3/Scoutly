import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:libyan_payments_for_mypay/libyan_payments_for_mypay.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/security/no_screenshot_mixin.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../models/payment_session.dart';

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
