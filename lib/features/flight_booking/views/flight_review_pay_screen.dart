import 'package:flutter/material.dart';

import '../../../core/booking/charge.dart';
import '../../../core/utils/city_names.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/booking_checkout.dart';
import '../../../global_widgets/payment_checkout_screen.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/flight_model.dart';
import '../view_models/flight_details_view_model.dart';
import 'flight_confirmation_screen.dart';
import 'flight_labels.dart';
import 'widgets/flight_checkout_widgets.dart';

/// Shows the whole booking once more, with the price that is paid.
class FlightReviewPayScreen extends StatelessWidget {
  const FlightReviewPayScreen({super.key, required this.details});

  /// Of the page before, which also closes it.
  final FlightDetailsViewModel details;

  Future<void> _pay(BuildContext context) async {
    final navigator = Navigator.of(context);
    final payment = await details.pay(checkoutFrom(context));
    if (!navigator.mounted || payment.outcome == FlightPaymentOutcome.busy) {
      return;
    }
    if (payment.draft case final draft?) {
      // The seats are paid; there is no way back to the form.
      await navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(
            builder: (_) => FlightConfirmationScreen(draft: draft)),
        (route) => route.isFirst,
      );
      return;
    }
    // Also when the customer went back to the form meanwhile.
    AppSnackbar.error(navigator.context,
        _problem(AppLocalizations.of(navigator.context), payment));
  }

  static String _problem(AppLocalizations l10n, FlightPayment payment) =>
      switch (payment.outcome) {
        FlightPaymentOutcome.seatsMissing => CheckoutLabels(l10n).seatsMissing,
        FlightPaymentOutcome.classFull => l10n.fareNotEnoughSeats,
        FlightPaymentOutcome.unverified =>
          payment.error ?? l10n.flightAvailabilityUnverified,
        FlightPaymentOutcome.conflict => l10n.flightConflictsBooking,
        FlightPaymentOutcome.seatsGone =>
          payment.error ?? l10n.seatsNoLongerAvailable,
        FlightPaymentOutcome.unpaid => PaymentCheckoutScreen.unpaidMessage(l10n,
            otherwise: l10n.paymentHoldReleased),
        FlightPaymentOutcome.stillHeld =>
          l10n.paymentHoldNotReleased(payment.error ?? ''),
        FlightPaymentOutcome.noPrice ||
        FlightPaymentOutcome.paid ||
        FlightPaymentOutcome.busy =>
          l10n.genericError,
      };

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: details, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final l10n = AppLocalizations.of(context);
    final labels = CheckoutLabels(l10n);
    final locale = Localizations.localeOf(context).languageCode;
    final passengers = [
      for (final traveler in details.travelers) traveler.passenger,
    ];
    final seats = [
      for (final traveler in details.seated)
        if (traveler.details.seat case final seat?) seat,
    ];
    final prices = details.prices;
    final charge = details.charge;
    final total = checkoutMoney(charge.currency, charge.amount, locale: locale);
    String money(double dollars) {
      final part = customerCharge(dollars);
      return checkoutMoney(part.currency, part.amount, locale: locale);
    }

    return CheckoutScaffold(
      header: FlightBookingFlowHeader(
        title: labels.reviewPay,
        activeStep: 1,
        onBack: () => Navigator.of(context).pop(),
      ),
      footer: CheckoutFooter(
        total: total,
        caption: labels.acceptTermsBelow,
        buttonLabel: labels.payAmount(total),
        onPressed: details.acceptsRules ? () => _pay(context) : null,
        loading: details.isSubmitting,
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 9, 16, 17),
        children: [
          _ItineraryCard(flight: details.flight, labels: labels),
          const SizedBox(height: 10),
          CheckoutPanel(
            padding: const EdgeInsets.all(13),
            child: Column(
              children: [
                for (final passenger in passengers)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        const CheckoutIconTile(
                            icon: Icons.person_outline_rounded),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                passenger.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              if (passenger.email.isNotEmpty)
                                Text(
                                  passenger.email,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: context.uiMuted, fontSize: 12),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          CheckoutPanel(
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Row(
              children: [
                const CheckoutIconTile(icon: Icons.lock_outline_rounded),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    labels.simulatedPayment,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          CheckoutPanel(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(labels.priceDetails,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w800)),
                const SizedBox(height: 9),
                CheckoutDataRow(
                  label: '${l10n.flightTicketPrice} × ${details.seated.length}',
                  value: money(prices.fares),
                ),
                for (final (label, amount) in [
                  (labels.seatFees, prices.seats),
                  (labels.extrasLabel, prices.extras),
                  (l10n.flightTaxesFees, prices.taxes),
                  (l10n.flightServiceFee, prices.fee),
                ])
                  if (amount > 0)
                    CheckoutDataRow(label: label, value: money(amount)),
                if (seats.isNotEmpty)
                  CheckoutDataRow(label: labels.seats, value: seats.join(', ')),
                const Divider(height: 20),
                CheckoutDataRow(
                  label: l10n.flightTotal,
                  value: total,
                  emphasis: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: details.acceptsRules,
            onChanged: (accepts) => details.acceptsRules = accepts ?? false,
            activeColor: context.uiPrimary,
            title: Text(
              labels.fareRules(labels.fareForClass(details.fare?.id ?? '')),
              style:
                  TextStyle(color: context.uiMuted, fontSize: 12, height: 1.35),
            ),
          ),
          Row(
            children: [
              Icon(Icons.lock_outline_rounded,
                  size: 14, color: context.uiMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  labels.securePayment(charge.currency),
                  style: TextStyle(color: context.uiMuted, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ItineraryCard extends StatelessWidget {
  final FlightModel flight;
  final CheckoutLabels labels;
  const _ItineraryCard({required this.flight, required this.labels});

  @override
  Widget build(BuildContext context) => CheckoutPanel(
        padding: const EdgeInsets.all(13),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _AirportTime(
                    code: flight.originCode,
                    city: flight.originCity,
                    time: checkoutClock(flight.departureTime),
                    alignment: CrossAxisAlignment.start,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      Text(flight.duration,
                          style:
                              TextStyle(color: context.uiMuted, fontSize: 12)),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(Icons.circle, size: 6, color: context.uiPrimary),
                          Expanded(
                            child: Container(
                              height: 1,
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              color: context.uiBorder,
                            ),
                          ),
                          Icon(Icons.flight_rounded,
                              size: 15, color: context.uiPrimary),
                          Expanded(
                            child: Container(
                              height: 1,
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              color: context.uiBorder,
                            ),
                          ),
                          Icon(Icons.circle, size: 6, color: context.uiPrimary),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _AirportTime(
                    code: flight.destinationCode,
                    city: flight.destinationCity,
                    time: checkoutClock(flight.arrivalTime),
                    alignment: CrossAxisAlignment.end,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${flight.airline} · ${flight.flightNumber}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.uiMuted, fontSize: 12),
                  ),
                ),
                Text(
                  flight.isDirect ? labels.direct : labels.stops(flight.stops),
                  style: TextStyle(color: context.uiMuted, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      );
}

class _AirportTime extends StatelessWidget {
  final String code;
  final String city;
  final String time;
  final CrossAxisAlignment alignment;
  const _AirportTime({
    required this.code,
    required this.city,
    required this.time,
    required this.alignment,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: alignment,
        children: [
          Text(code,
              style: TextStyle(
                  color: context.uiInk,
                  fontSize: 17,
                  fontWeight: FontWeight.w800)),
          Text(time,
              style: TextStyle(
                  color: context.uiInk,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
          Text(localizedCityName(city, AppLocalizations.of(context)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.uiMuted, fontSize: 12)),
        ],
      );
}
