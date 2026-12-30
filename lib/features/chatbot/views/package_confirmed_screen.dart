import 'package:flutter/material.dart';

import '../../../core/mvvm/view_model_builder.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/utils/price_format.dart';
import '../../../global_widgets/app_shell.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/package_booking.dart';
import '../../flight_booking/views/flight_labels.dart';
import '../../flight_booking/views/tickets_pdf.dart';
import '../view_models/package_confirmed_view_model.dart';
import 'package_labels.dart';

/// Every booking a paid package became, with the tickets of its flights.
class PackageConfirmedScreen extends StatelessWidget {
  const PackageConfirmedScreen({
    super.key,
    required this.receipt,
    this.create = PackageConfirmedViewModel.new,
  });

  final PackageReceipt receipt;
  final PackageConfirmedViewModel Function() create;

  Future<void> _saveTickets(
      BuildContext context,
      PackageConfirmedViewModel viewModel,
      PackageFlightBooking flight,
      String reference) async {
    final l10n = AppLocalizations.of(context);
    final labels = CheckoutLabels(l10n);
    final locale = Localizations.localeOf(context).languageCode;
    final item = flight.item;
    final price = formatPrice(context, item.price ?? 0);
    final isSaved = await viewModel.saveTickets(() async {
      final file = await buildTicketsPdf(
        flight: item.toFlight(),
        reference: reference,
        seatClassLabel:
            labels.fareForClass('${item.details['seat_class'] ?? 'economy'}'),
        totalText: price,
        tickets: ticketEntries(
          reference: reference,
          travelers: flight.travelers,
          fallbackSeats: flight.seats,
          typeLabel: (_) => labels.adult,
          onLap: labels.onLap,
        ),
        rtl: locale == 'ar',
        locale: locale,
        labels: TicketPdfLabels.of(l10n, travelers: flight.travelers.length),
      );
      await shareTicketsPdf(file, reference);
    });
    if (!isSaved && context.mounted) {
      AppSnackbar.error(context, labels.pdfFailed);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ViewModelBuilder(create: create, builder: _page);

  Widget _page(BuildContext context, PackageConfirmedViewModel viewModel) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) AppDockBar.leaveTo(context, 3);
      },
      child: Scaffold(
        backgroundColor: context.uiPageBackground,
        appBar: AppBar(
          title: Text(l10n.packageConfirmedTitle),
          automaticallyImplyLeading: false,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Icon(Icons.check_circle_rounded,
                color: context.uiSuccess, size: 64),
            const SizedBox(height: 8),
            Text(l10n.packageReference(receipt.reference),
                key: const ValueKey('package-reference'),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text(
              formatCurrencyAmount(receipt.paid.amount, receipt.paid.currency,
                  locale: locale),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.uiMuted),
            ),
            const SizedBox(height: 16),
            for (final booking in receipt.bookings)
              _BookingCard(
                booking: booking,
                onSaveTickets: switch (booking.flight) {
                  final flight? when !viewModel.isSaving => () => _saveTickets(
                      context, viewModel, flight, booking.reference),
                  _ => null,
                },
              ),
            const SizedBox(height: 8),
            if (viewModel.isSimulated)
              Text(l10n.packageSimulatedPayment,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.uiMuted, fontSize: 12)),
            const SizedBox(height: 12),
            AppButton(
              key: const ValueKey('package-go-to-trips'),
              onPressed: () => AppDockBar.leaveTo(context, 3),
              child: Text(l10n.packageGoToTrips),
            ),
          ],
        ),
      ),
    );
  }
}

/// One service of the package; a flight has tickets.
class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, required this.onSaveTickets});

  final PackageBooking booking;

  /// Null while tickets are being saved.
  final VoidCallback? onSaveTickets;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final price = booking.price;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(packageIcon(booking.type), color: context.uiPrimary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(packageLabel(l10n, booking.type),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              if (booking.isRequested)
                Text(l10n.packageStatusRequested,
                    style: TextStyle(
                        color: context.uiWarning, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          Text(booking.summary,
              style: TextStyle(color: context.uiMuted, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            '${l10n.packageReference(booking.reference)} · '
            '${price == null ? l10n.packagePriceByPartner : formatPrice(context, price)}',
            style: const TextStyle(fontSize: 12),
          ),
          if (booking.type == 'visa') ...[
            const SizedBox(height: 6),
            Text(l10n.packageVisaNote,
                style: TextStyle(color: context.uiMuted, fontSize: 12)),
          ],
          if (booking.flight != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.icon(
                onPressed: onSaveTickets,
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text(l10n.packageDownloadTickets),
                variant: AppButtonVariant.text,
              ),
            ),
        ],
      ),
    );
  }
}
