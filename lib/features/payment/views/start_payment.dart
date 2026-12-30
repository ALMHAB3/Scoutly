import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/services/kept_payments.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/payment_attempt_receipt.dart';
import '../../../models/payment_session.dart';
import '../view_models/payment_desk.dart';
import 'hosted_payment_screen.dart';
import 'native_payment_screen.dart';
import 'payment_method_screen.dart';
import 'payment_wait_screen.dart';
import 'simulated_payment_screen.dart';

/// Lets the customer pay for something. Null when nothing was paid; tell the
/// customer why with [unpaidMessage].
///
/// [methodHeader] and [methodSummary] are shown on the page where the
/// customer chooses how to pay.
Future<PaymentAttemptReceipt?> startPayment(
  BuildContext context, {
  required double amount,
  String currencyCode = 'USD',
  required String description,
  required String reference,
  int? tripRequestId,
  Widget? methodHeader,
  Widget? methodSummary,
}) async {
  final shownCurrency = currencyCode.toUpperCase();
  final result = await PaymentDesk().pay(
    (
      amount: amount,
      currencyCode: currencyCode,
      description: description,
      reference: reference,
      tripRequestId: tripRequestId,
    ),
    (
      areOpen: () => context.mounted,
      takesNative: NativePaymentScreen.supported,
      chooseMethod: (methods) => PaymentMethodScreen.choose(
            context,
            methods: methods,
            amount: amount,
            currencyCode: shownCurrency,
            description: description,
            header: methodHeader,
            summary: methodSummary,
          ),
      pay: (session) => Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => switch (session.flow) {
                PaymentFlow.simulated => SimulatedPaymentScreen(
                    amount: amount, currencyCode: shownCurrency),
                PaymentFlow.native => NativePaymentScreen(session: session),
                PaymentFlow.redirect => kIsWeb
                    ? PaymentWaitScreen(session: session)
                    : HostedPaymentScreen(session: session),
              },
            ),
          ),
    ),
  );
  if (context.mounted) {
    if (result.isReused) {
      AppSnackbar.info(context, AppLocalizations.of(context).paymentReused);
    }
    if (result.error case final error?) AppSnackbar.error(context, error);
  }
  return result.receipt;
}

/// Why the last [startPayment] did not end in a payment.
String unpaidMessage(AppLocalizations l10n, {String? otherwise}) =>
    KeptPayments.instance.outcomeUnknown
        ? l10n.paymentUnconfirmed
        : otherwise ?? l10n.paymentFailedMessage;

/// The booking failure, telling a customer who paid that they will not be
/// charged again.
String bookingFailedMessage(
  AppLocalizations l10n,
  String? error, {
  required int? attemptId,
}) {
  final message = error ?? l10n.genericError;
  return attemptId != null && KeptPayments.instance.holds(attemptId)
      ? '$message\n${l10n.paymentKept}'
      : message;
}
