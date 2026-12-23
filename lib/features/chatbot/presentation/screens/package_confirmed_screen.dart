import 'package:flutter/material.dart';

import '../../../../core/services/api_service.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/app_shell.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_model.dart';
import '../../../../models/travel_package_proposal.dart';
import '../../../flight_booking/logic/flight_checkout_passenger.dart';
import '../../../flight_booking/logic/tickets_pdf.dart';
import '../../../flight_booking/presentation/screens/flight_checkout_shared_components.dart';
import '../widgets/package_card.dart';

/// Every booking a confirmed package created, with the flight tickets PDF.
class PackageConfirmedScreen extends StatefulWidget {
  final TravelPackageProposal proposal;
  final Map<String, dynamic> result;

  /// Flight listing id → travelers with their seats (for the tickets PDF).
  final Map<String, List<FlightCheckoutPassenger>> travelers;
  final double paidAmount;
  final String paidCurrency;

  const PackageConfirmedScreen({
    super.key,
    required this.proposal,
    required this.result,
    required this.travelers,
    required this.paidAmount,
    required this.paidCurrency,
  });

  @override
  State<PackageConfirmedScreen> createState() => _PackageConfirmedScreenState();
}

class _PackageConfirmedScreenState extends State<PackageConfirmedScreen> {
  bool _savingPdf = false;

  List<Map<String, dynamic>> get _bookings => (widget.result['bookings'] is List
          ? widget.result['bookings'] as List
          : const [])
      .whereType<Map>()
      .map((b) => Map<String, dynamic>.from(b))
      .toList();

  Future<void> _saveTickets(
      TravelPackageItem flightItem, String reference) async {
    if (_savingPdf) return;
    final l10n = AppLocalizations.of(context);
    final labels = CheckoutLabels(l10n);
    final ar = l10n.localeName.startsWith('ar');
    final d = flightItem.details;
    final travelers = widget.travelers['${d['listing_id']}'] ?? const [];
    final departure =
        DateTime.tryParse('${d['departure_time']}') ?? DateTime.now();
    final arrival = DateTime.tryParse('${d['arrival_time']}') ?? departure;
    final flight = FlightModel(
      id: 'partner-${d['listing_id']}',
      airline: '${d['airline'] ?? ''}',
      airlineCode: '',
      flightNumber: '${d['flight_number'] ?? ''}',
      originCode: '${d['origin_code'] ?? ''}',
      originCity: '${d['origin_city'] ?? ''}',
      destinationCode: '${d['destination_code'] ?? ''}',
      destinationCity: '${d['destination_city'] ?? ''}',
      departureTime: departure,
      arrivalTime: arrival,
      durationMinutes: arrival.difference(departure).inMinutes,
      isDirect: true,
      stops: 0,
      economyPrice: flightItem.price ?? 0,
      seatsAvailable: 0,
    );
    setState(() => _savingPdf = true);
    try {
      final bytes = await buildTicketsPdf(
        flight: flight,
        reference: reference,
        seatClassLabel: labels.fareForClass('${d['seat_class'] ?? 'economy'}'),
        totalText: formatPrice(context, flightItem.price ?? 0),
        tickets: ticketEntries(
          reference: reference,
          travelers: travelers,
          fallbackSeats: [for (final t in travelers) t.seat ?? ''],
          typeLabel: (_) => labels.adult,
          onLap: labels.onLap,
        ),
        rtl: ar,
        locale: Localizations.localeOf(context).languageCode,
        labels: TicketPdfLabels(
          title: ar ? 'تذاكر' : 'Tickets',
          passenger: ar ? 'المسافر' : 'Passenger',
          seat: ar ? 'المقعد' : 'Seat',
          seatClass: ar ? 'الدرجة' : 'Class',
          flight: ar ? 'الرحلة' : 'Flight',
          date: ar ? 'التاريخ' : 'Date',
          departure: ar ? 'الإقلاع' : 'Departure',
          arrival: ar ? 'الوصول' : 'Arrival',
          duration: ar ? 'المدة' : 'Duration',
          reference: l10n.flightBookingReferenceLabel,
          total: labels.travellerPrice(travelers.length),
          ticket: ar ? 'التذكرة' : 'Ticket',
        ),
      );
      await shareTicketsPdf(bytes, reference);
    } catch (_) {
      if (mounted) {
        AppSnackbar.error(
            context, ar ? 'تعذّر إنشاء ملف PDF' : 'Could not create the PDF');
      }
    } finally {
      if (mounted) setState(() => _savingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final flights = widget.proposal.flights;
    var flightIndex = 0;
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
            Text(l10n.packageReference('${widget.result['reference'] ?? ''}'),
                key: const ValueKey('package-reference'),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text(
              formatCurrencyAmount(widget.paidAmount, widget.paidCurrency,
                  locale: locale),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.uiMuted),
            ),
            const SizedBox(height: 16),
            for (final booking in _bookings)
              () {
                final type = '${booking['type']}';
                final requested = booking['status'] == 'requested';
                final reference = '${booking['reference'] ?? ''}';
                final flightItem =
                    type == 'flight' && flightIndex < flights.length
                        ? flights[flightIndex++]
                        : null;
                final price = booking['price'];
                return AppCard(
                  key: ValueKey('package-booking-$type'),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(PackageCard.iconFor(type),
                              color: context.uiPrimary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(PackageCard.labelFor(l10n, type),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                          ),
                          if (requested)
                            Text(l10n.packageStatusRequested,
                                style: TextStyle(
                                    color: context.uiWarning,
                                    fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${booking['summary'] ?? ''}',
                          style:
                              TextStyle(color: context.uiMuted, fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(
                        '${l10n.packageReference(reference)} · '
                        '${price is num ? formatPrice(context, price.toDouble()) : l10n.packagePriceByPartner}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      if (type == 'visa') ...[
                        const SizedBox(height: 6),
                        Text(l10n.packageVisaNote,
                            style: TextStyle(
                                color: context.uiMuted, fontSize: 12)),
                      ],
                      if (flightItem != null)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: AppButton.icon(
                            onPressed: _savingPdf
                                ? null
                                : () => _saveTickets(flightItem, reference),
                            icon: const Icon(Icons.picture_as_pdf_outlined,
                                size: 18),
                            label: Text(l10n.packageDownloadTickets),
                            variant: AppButtonVariant.text,
                          ),
                        ),
                    ],
                  ),
                );
              }(),
            const SizedBox(height: 8),
            // Only while the server runs the payment simulator.
            ValueListenableBuilder<bool?>(
              valueListenable: ApiService.instance.livePayments,
              builder: (context, live, _) => live == false
                  ? Text(l10n.packageSimulatedPayment,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.uiMuted, fontSize: 12))
                  : const SizedBox.shrink(),
            ),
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
