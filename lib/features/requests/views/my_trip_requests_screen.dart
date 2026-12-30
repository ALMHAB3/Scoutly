import 'package:flutter/material.dart';

import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/payment_checkout_screen.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/customer_request.dart';
import '../view_models/my_trip_requests_view_model.dart';
import 'widgets/request_widgets.dart';
import 'widgets/trip_request_card.dart';

/// The trips the customer asked for and what was decided.
class MyTripRequestsScreen extends StatelessWidget {
  const MyTripRequestsScreen({super.key});

  Future<void> _pay(BuildContext context, MyTripRequestsViewModel requests,
      TripRequest request) async {
    final l10n = AppLocalizations.of(context);
    final result = await requests.pay(
      request,
      checkout: (amount, currency) async => context.mounted
          ? PaymentCheckoutScreen.start(
              context,
              amountUsd: amount,
              currencyCode: currency,
              description: request
                  .displayTitle(Localizations.localeOf(context).languageCode),
              referenceId: 'trip-request-${request.id}',
              tripRequestId: request.id,
            )
          : null,
    );
    if (result == null || !context.mounted) return;
    switch (result.outcome) {
      case PayOutcome.paid:
        AppSnackbar.success(context, l10n.tripRequestPaidBody);
      case PayOutcome.unpaid:
        AppSnackbar.error(context, PaymentCheckoutScreen.unpaidMessage(l10n));
      case PayOutcome.failed:
        AppSnackbar.error(
            context,
            PaymentCheckoutScreen.bookingFailedMessage(l10n, result.error,
                attemptId: result.attemptId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.tripRequestsMine)),
      body: ViewModelBuilder(
        create: () => MyTripRequestsViewModel()..reload(),
        builder: (_, requests) => RequestList(
          viewModel: requests,
          icon: Icons.luggage_outlined,
          emptyTitle: l10n.tripRequestsEmptyTitle,
          emptyBody: l10n.tripRequestsEmptyBody,
          itemBuilder: (item) => TripRequestCard(
            request: item,
            actions: item.payable
                ? AppButton(
                    key: ValueKey('trip-request-pay-${item.id}'),
                    onPressed: () => _pay(context, requests, item),
                    loading: requests.isPaying(item.id),
                    child: Text(l10n.tripRequestPayNow),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}
