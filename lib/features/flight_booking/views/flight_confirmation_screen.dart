import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/city_names.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/flight_booking_model.dart';
import '../../../models/flight_checkout_passenger.dart';
import '../view_models/flight_confirmation_view_model.dart';
import 'flight_labels.dart';
import 'tickets_pdf.dart';
import 'widgets/flight_checkout_widgets.dart';
import 'widgets/flight_ticket_card.dart';

/// Confirms a paid flight and shows its tickets.
class FlightConfirmationScreen extends StatefulWidget {
  const FlightConfirmationScreen({
    super.key,
    required this.draft,
    this.create = FlightConfirmationViewModel.new,
  });

  final FlightBookingDraft draft;
  final FlightConfirmationViewModel Function(FlightBookingDraft draft) create;

  @override
  State<FlightConfirmationScreen> createState() =>
      _FlightConfirmationScreenState();
}

class _FlightConfirmationScreenState extends State<FlightConfirmationScreen> {
  late final _viewModel = widget.create(widget.draft);
  bool _isStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isStarted) return;
    _isStarted = true;
    _confirm();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _confirm() {
    final l10n = AppLocalizations.of(context);
    _viewModel.confirm(
        title: l10n.notifBookingConfirmedTitle, subtitle: _route(l10n));
  }

  String _route(AppLocalizations l10n) => l10n.flightRouteTitle(
        localizedCityName(_viewModel.draft.flight.originCity, l10n),
        localizedCityName(_viewModel.draft.flight.destinationCity, l10n),
      );

  /// Saves all tickets in one file, a page for each traveler.
  Future<void> _save(String paid) async {
    final l10n = AppLocalizations.of(context);
    final labels = CheckoutLabels(l10n);
    final locale = Localizations.localeOf(context).languageCode;
    final draft = _viewModel.draft, reference = _viewModel.reference;
    final saved = await _viewModel.saveTickets(() async {
      final file = await buildTicketsPdf(
        flight: draft.flight,
        reference: reference,
        seatClassLabel: seatClassLabel(draft.seatClass, l10n),
        totalText: paid,
        tickets: ticketEntries(
          reference: reference,
          travelers: draft.travelers,
          fallbackSeats: _viewModel.seats,
          typeLabel: labels.typeLabel,
          onLap: labels.onLap,
          fallbackName: _viewModel.customerName,
        ),
        rtl: locale == 'ar',
        locale: locale,
        labels: TicketPdfLabels.of(l10n, travelers: draft.travelers.length),
      );
      await shareTicketsPdf(file, reference);
    });
    if (!saved && mounted) AppSnackbar.error(context, labels.pdfFailed);
  }

  void _backToHome() =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      appBar: AppBar(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: AppColors.white,
        // The theme's title colour is dark and would win over foregroundColor.
        titleTextStyle: Theme.of(context)
            .appBarTheme
            .titleTextStyle
            ?.copyWith(color: AppColors.white),
        title: Text(l10n.flightBookingConfirmed),
      ),
      body: _viewModel.isLoading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ScoutlyLoadingIndicator(),
                  const SizedBox(height: 16),
                  Text(
                    l10n.flightBookingInProgress,
                    style: const TextStyle(color: AppColors.white),
                  ),
                ],
              ),
            )
          : _viewModel.hasFailed
              ? _ConfirmationError(
                  message: _viewModel.error ?? l10n.flightConfirmationError,
                  onRetry: _confirm,
                  onBack: _backToHome,
                )
              : _tickets(context, l10n),
    );
  }

  Widget _tickets(BuildContext context, AppLocalizations l10n) {
    final labels = CheckoutLabels(l10n);
    final draft = _viewModel.draft;
    final flight = draft.flight, travelers = draft.travelers;
    final seats = _viewModel.seats, extras = _viewModel.extras;
    final passengerName = _viewModel.customerName;
    // The server answers with its own total in dollars; this is what was paid.
    final paid = checkoutMoney(draft.currencyCode, draft.totalPrice,
        locale: Localizations.localeOf(context).languageCode);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(
            MaterialLocalizations.of(context)
                .formatMediumDate(flight.departureTime),
            style: const TextStyle(
              color: AppColors.darkTextSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.flightRouteTitle(
              localizedCityName(flight.originCity, l10n),
              localizedCityName(flight.destinationCity, l10n),
            ),
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          if (travelers.length <= 1)
            FlightTicketCard(
              flight: flight,
              reference: _viewModel.reference,
              seats: seats,
              seatClass: draft.seatClass,
              totalPrice: draft.totalPrice,
              currencyCode: draft.currencyCode,
              passengerName:
                  travelers.isNotEmpty && travelers.first.name.trim().isNotEmpty
                      ? travelers.first.name
                      : passengerName,
            )
          else ...[
            // A ticket for every traveler (own name, seat and code) under
            // one booking reference; the total is shown once below.
            for (final (i, traveler) in travelers.indexed) ...[
              if (i > 0) const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
                child: Text(
                  labels.ticketHeading(i, travelers.length, traveler.type),
                  style: const TextStyle(
                    color: AppColors.darkTextSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FlightTicketCard(
                key: ValueKey('ticket-$i'),
                flight: flight,
                reference: _viewModel.reference,
                ticketCode: '${_viewModel.reference}-${i + 1}',
                seats: [
                  traveler.seat ??
                      (traveler.type == FlightTravelerType.infant
                          ? labels.onLap
                          : '—'),
                ],
                seatClass: draft.seatClass,
                totalPrice: null,
                currencyCode: draft.currencyCode,
                passengerName: traveler.name,
              ),
            ],
            const SizedBox(height: 22),
            _BookingTotal(
              reference: _viewModel.reference,
              travelers: travelers.length,
              paid: paid,
            ),
          ],
          if (extras.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final extra in extras)
                  _TicketExtraChip(
                    label: extra == 'extra_baggage'
                        ? l10n.flightExtraBaggage
                        : l10n.flightFlexibleTicket,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          Center(
            child: AppButton.icon(
              key: const ValueKey('save-tickets-pdf'),
              onPressed: _viewModel.isSaving ? null : () => _save(paid),
              icon: _viewModel.isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: ScoutlyLoadingIndicator(color: AppColors.white),
                    )
                  : const Icon(Icons.picture_as_pdf_rounded, size: 20),
              label: Text(
                labels.saveTickets(travelers.length),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.white,
                side: const BorderSide(color: AppColors.white54),
                minimumSize: const Size(260, 50),
                shape: const StadiumBorder(),
              ),
              variant: AppButtonVariant.secondary,
            ),
          ),
          const SizedBox(height: 14),
          AppButton.label(
            text: l10n.flightBackToHome,
            onPressed: _backToHome,
            iconData: Icons.home_rounded,
          ),
        ],
      ),
    );
  }
}

/// The price of all tickets together.
class _BookingTotal extends StatelessWidget {
  const _BookingTotal(
      {required this.reference, required this.travelers, required this.paid});

  final String reference;
  final int travelers;
  final String paid;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      key: const ValueKey('booking-total'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.flightBookingReferenceLabel,
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 12)),
                Text(reference,
                    style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                CheckoutLabels(l10n).travellerPrice(travelers),
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 12),
              ),
              Text(
                paid,
                style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TicketExtraChip extends StatelessWidget {
  final String label;

  const _TicketExtraChip({required this.label});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.darkSurfaceSecondary,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_outline_rounded,
              size: 16,
              color: AppColors.primaryLight,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
}

class _ConfirmationError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  const _ConfirmationError({
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded,
                color: AppColors.darkDanger, size: 52),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.white),
            ),
            const SizedBox(height: 20),
            AppButton.label(
              text: l10n.retry,
              iconData: Icons.refresh_rounded,
              onPressed: onRetry,
            ),
            const SizedBox(height: 10),
            AppButton(
              onPressed: onBack,
              child: Text(l10n.flightBackToHome),
              variant: AppButtonVariant.text,
              style:
                  TextButton.styleFrom(foregroundColor: AppColors.darkPrimary),
            ),
          ],
        ),
      ),
    );
  }
}
