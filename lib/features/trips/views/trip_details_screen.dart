import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/money_format.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/boarding_pass_card.dart';
import '../../../global_widgets/confirm_dialog.dart';
import '../../../global_widgets/ticket_qr_screen.dart';
import '../../flight_booking/views/flight_labels.dart';
import '../../flight_booking/views/tickets_pdf.dart';
import '../view_models/trip_details_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/trip_model.dart';
import '../../../global_widgets/ui/ui.dart';

class TripDetailsScreen extends StatefulWidget {
  const TripDetailsScreen(
      {super.key, required this.trip, this.create = TripDetailsViewModel.new});

  final TripModel trip;
  final TripDetailsViewModel Function(TripModel trip) create;

  @override
  State<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends State<TripDetailsScreen> {
  late final _viewModel = widget.create(widget.trip);

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _shareTrip() async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final trip = _viewModel.trip;
    final date = DateTimeUtils.formatDate(trip.departureDate, locale: locale);
    final text = l10n.tripShareText(
        trip.originCode, trip.destinationCode, date, trip.flightNumber);
    await Share.share(text);
  }

  Future<void> _downloadTicket(String price) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final trip = _viewModel.trip, reference = trip.bookingRef!;
    return downloadTickets(
      context,
      _viewModel,
      reference: reference,
      make: () => buildTicketsPdf(
        flight: trip.toFlight(),
        reference: reference,
        seatClassLabel: seatClassLabel(trip.seatClass ?? '', l10n),
        totalText: price,
        tickets: [
          TicketPdfEntry(
            passengerName: _viewModel.bookedBy,
            typeLabel: '',
            seat: trip.selectedSeats.join(', '),
            code: reference,
          ),
        ],
        rtl: locale == 'ar',
        locale: locale,
        labels: TicketPdfLabels.of(l10n),
      ),
    );
  }

  Future<void> _cancelTrip() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showAppConfirmDialog(
      context,
      title: l10n.cancelTripConfirmTitle,
      message: l10n.cancelTripConfirmMessage,
      confirmLabel: l10n.cancelTrip,
      isDanger: true,
    );
    if (!ok || !mounted) return;
    final result = await _viewModel.cancel(note: l10n.notifTripCancelledTitle);
    if (result == null || !mounted) return;
    if (result.isFailure) {
      AppSnackbar.error(context, result.errorMessage!);
      return;
    }
    AppSnackbar.success(context, l10n.flightRefundRequested);
    // There is nothing left to do with this flight here.
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final trip = _viewModel.trip;
    final bookedAmount = trip.bookingDisplayAmount ?? trip.price ?? 0;
    final bookedCurrency = trip.bookingDisplayAmount == null
        ? trip.priceCurrencyCode
        : trip.bookingCurrencyCode;
    final bookedPriceLabel = formatBookingCurrencyAmount(
      bookedAmount,
      bookedCurrency,
      locale: locale,
      decimalDigits: 2,
    );
    return Scaffold(
      body: ScoutlyRefreshIndicator(
        onRefresh: _viewModel.refresh,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 120,
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.white,
              pinned: true,
              flexibleSpace: FlexibleSpaceBar(
                title: Text(l10n.tripDetails,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: AppColors.white)),
                background: Container(
                    decoration: const BoxDecoration(
                        gradient: AppColors.primaryGradient)),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  BoardingPassCard(trip: trip)
                      .animate()
                      .fade(duration: 400.ms)
                      .slideY(begin: 0.1, end: 0),
                  const SizedBox(height: 24),
                  _DetailSection(title: l10n.tripsFlightInfo, children: [
                    _DetailRow(l10n.flightNumber, trip.flightNumber,
                        Icons.flight_rounded),
                    _DetailRow(l10n.tripsAirline, trip.airline ?? '-',
                        Icons.airlines_rounded),
                    _DetailRow(l10n.seatClass, trip.seatClass ?? 'Economy',
                        Icons.airline_seat_recline_normal_rounded),
                    _DetailRow(
                        l10n.tripsTripType,
                        trip.isDirect ? l10n.direct : l10n.withStop,
                        Icons.connecting_airports_rounded),
                  ]).animate().fade(delay: 200.ms),
                  const SizedBox(height: 16),
                  _DetailSection(title: l10n.tripsSchedule, children: [
                    _DetailRow(
                        l10n.departureDate,
                        DateTimeUtils.formatDate(trip.departureDate,
                            locale: locale),
                        Icons.calendar_today_outlined),
                    if (trip.returnDate != null)
                      _DetailRow(
                          l10n.returnDate,
                          DateTimeUtils.formatDate(trip.returnDate!,
                              locale: locale),
                          Icons.calendar_today_outlined),
                  ]).animate().fade(delay: 280.ms),
                  if (trip.bookingRef != null ||
                      trip.selectedSeats.isNotEmpty ||
                      trip.extras.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _DetailSection(title: l10n.tripsBookingDetails, children: [
                      if (trip.bookingRef != null)
                        _DetailRow(l10n.bookingRef, trip.bookingRef!,
                            Icons.confirmation_num_rounded),
                      if (trip.bookingDisplayAmount != null ||
                          trip.price != null)
                        _DetailRow(
                          l10n.tripsTotalPrice,
                          bookedPriceLabel,
                          Icons.attach_money_rounded,
                        ),
                      if (trip.selectedSeats.isNotEmpty)
                        _DetailRow(
                            l10n.tripSeatsLabel,
                            trip.selectedSeats.join(', '),
                            Icons.airline_seat_recline_normal_rounded),
                      if (trip.extras.isNotEmpty)
                        _DetailRow(l10n.tripExtrasLabel, trip.extras.join(', '),
                            Icons.luggage_rounded),
                    ]).animate().fade(delay: 360.ms),
                  ],
                  if (trip.refundStatus != null) ...[
                    const SizedBox(height: 16),
                    _DetailSection(
                      title: l10n.flightRefundStatusTitle,
                      children: [
                        _DetailRow(
                            l10n.flightRefundPendingLabel,
                            l10n.flightRefundPendingValue,
                            Icons.hourglass_top_rounded),
                        _DetailRow(
                            l10n.flightRefundMethodLabel,
                            l10n.flightRefundOriginalMethod,
                            Icons.credit_card_rounded),
                      ],
                    ),
                  ],
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: AppButton.icon(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => TicketQrScreen(
                                    title:
                                        '${trip.originCode} → ${trip.destinationCode}',
                                    subtitle: trip.flightNumber,
                                    refCode:
                                        trip.bookingRef ?? trip.id.toString(),
                                    details: [
                                      if (trip.selectedSeats.isNotEmpty)
                                        '${l10n.tripSeatsLabel}: ${trip.selectedSeats.join(', ')}',
                                      if (trip.extras.isNotEmpty)
                                        '${l10n.tripExtrasLabel}: ${trip.extras.join(', ')}',
                                    ],
                                  ))),
                      icon: const Icon(Icons.qr_code_rounded, size: 16),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          l10n.yourTicket,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                      variant: AppButtonVariant.secondary,
                    ),
                  ).animate().fade(delay: 420.ms),
                  if (_viewModel.hasTicket) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: AppButton.icon(
                        onPressed: _viewModel.isSaving
                            ? null
                            : () => _downloadTicket(bookedPriceLabel),
                        loading: _viewModel.isSaving,
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: Text(l10n.tripDownloadTicket),
                        variant: AppButtonVariant.secondary,
                      ),
                    ).animate().fade(delay: 430.ms),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: AppButton.icon(
                      onPressed: _shareTrip,
                      icon: const Icon(Icons.share_rounded, size: 16),
                      label: Text(l10n.share),
                    ),
                  ).animate().fade(delay: 440.ms),
                  if (_viewModel.canCancel) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: AppButton.icon(
                        onPressed: _viewModel.isCancelling ? null : _cancelTrip,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.uiDanger,
                          side: BorderSide(color: context.uiDanger),
                        ),
                        icon: _viewModel.isCancelling
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: ScoutlyLoadingIndicator())
                            : const Icon(Icons.cancel_outlined, size: 16),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _viewModel.isCancelling
                                ? l10n.cancellingTrip
                                : l10n.cancelTrip,
                            maxLines: 1,
                            softWrap: false,
                          ),
                        ),
                        variant: AppButtonVariant.secondary,
                      ),
                    ).animate().fade(delay: 500.ms),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _DetailSection({
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Text(title,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          ),
          Divider(height: 1, color: context.uiBorder),
          ...children.map((c) => Column(children: [
                c,
                if (c != children.last)
                  Divider(height: 1, color: context.uiBorder, indent: 52)
              ])),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  const _DetailRow(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
                color: context.uiTint, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: context.uiPrimary, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Text(label,
                  style: TextStyle(color: context.uiMuted, fontSize: 13))),
          Text(value,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        ],
      ),
    );
  }
}
