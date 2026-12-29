import 'package:flutter/material.dart';

import '../core/booking/booking_desk.dart';
import '../l10n/app_localizations.dart';
import 'app_snackbar.dart';
import 'booking_loading_overlay.dart';
import 'payment_checkout_screen.dart';

/// The payment page, as the view models ask for it.
Checkout checkoutFrom(BuildContext context) => ({
      required charge,
      required description,
      required reference,
    }) async =>
        context.mounted
            ? PaymentCheckoutScreen.start(
                context,
                amountUsd: charge.amount,
                currencyCode: charge.currency,
                description: description,
                referenceId: reference,
              )
            : null;

/// Covers the page while the booking is saved.
BookingSaver savingOverlay(BuildContext context,
        {required String title, required String subtitle}) =>
    (save) => context.mounted
        ? BookingLoadingOverlay.run(context,
            title: title, subtitle: subtitle, action: save)
        : save();

/// Tells the customer why nothing was booked. [soldOut] is said when nothing
/// is left for the dates.
void showBookingProblem(BuildContext context, BookingResult result,
    {String? soldOut}) {
  final l10n = AppLocalizations.of(context);
  final message = switch (result.outcome) {
    BookingOutcome.booked => null,
    BookingOutcome.soldOut => soldOut ?? l10n.genericError,
    BookingOutcome.taken => l10n.bookingScheduleConflict,
    BookingOutcome.unpaid => PaymentCheckoutScreen.unpaidMessage(l10n),
    BookingOutcome.failed => PaymentCheckoutScreen.bookingFailedMessage(
        l10n, result.error,
        attemptId: result.attemptId),
  };
  if (message != null) AppSnackbar.error(context, message);
}
