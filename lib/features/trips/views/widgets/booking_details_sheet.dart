import 'package:flutter/material.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/confirm_dialog.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/review_form_sheet.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/booking_model.dart';
import '../../../../models/transfer_model.dart';
import '../../../transfers/presentation/screens/taxi_ride_screen.dart';
import '../../../transfers/presentation/widgets/taxi_ride_status_card.dart';
import '../../view_models/booking_details_view_model.dart';
import '../../view_models/trip_item.dart';
import 'trip_item_card.dart';

/// Shows a booking or a ride; a flight has a screen of its own.
Future<void> showBookingDetailsSheet(BuildContext context, TripItem item) {
  final transfer = item.transfer;
  final booking = item.booking;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => transfer != null
        ? _RideDetails(item: item, ride: transfer)
        : BookingDetailsSheet(item: item, booking: booking!),
  );
}

class BookingDetailsSheet extends StatefulWidget {
  const BookingDetailsSheet({
    super.key,
    required this.item,
    required this.booking,
    this.create = BookingDetailsViewModel.new,
  });

  final TripItem item;
  final BookingModel booking;
  final BookingDetailsViewModel Function(BookingModel booking) create;

  @override
  State<BookingDetailsSheet> createState() => _BookingDetailsSheetState();
}

class _BookingDetailsSheetState extends State<BookingDetailsSheet> {
  late final _viewModel = widget.create(widget.booking);

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _review() {
    final booking = widget.booking;
    Navigator.pop(context);
    ReviewFormSheet.show(context,
        itemId: booking.id, itemType: booking.type.name);
  }

  Future<void> _cancel() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.cancelBookingConfirmTitle,
      message: l10n.cancelBookingConfirmMessage,
      confirmLabel: l10n.cancelBooking,
      isDanger: true,
    );
    if (!confirmed || !mounted) return;
    final result = await _viewModel.cancel();
    if (result == null || !mounted) return;
    if (result.isFailure) {
      AppSnackbar.error(context, result.errorMessage!);
      return;
    }
    AppSnackbar.success(context, l10n.bookingCancelledSuccess);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _sheet(context),
      );

  Widget _sheet(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final item = widget.item;
    final booking = widget.booking;
    final refCode = booking.refCode;
    final price = booking.price;
    final paid = booking.bookingDisplayAmount;
    final paidCurrency = booking.bookingCurrencyCode;
    return _DetailsPage(
      item: item,
      children: [
        _DetailLine(Icons.calendar_today_outlined,
            DateTimeUtils.formatDate(booking.date, locale: locale)),
        if (refCode != null)
          _DetailLine(Icons.confirmation_num_rounded, refCode),
        if (paid != null && paidCurrency != null)
          _DetailLine(
            Icons.attach_money_rounded,
            formatBookingCurrencyAmount(paid, paidCurrency, locale: locale),
          )
        else if (price != null)
          _PriceLine(price),
        const SizedBox(height: 16),
        if (item.canReview)
          SizedBox(
            width: double.infinity,
            child: AppButton.icon(
              onPressed: _review,
              icon: const Icon(Icons.rate_review_outlined, size: 16),
              label: Text(l10n.writeAReview),
              variant: AppButtonVariant.secondary,
            ),
          ),
        if (item.isOpen) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: AppButton.icon(
              onPressed: _viewModel.isCancelling ? null : _cancel,
              icon: _viewModel.isCancelling
                  ? const SizedBox(
                      width: 16, height: 16, child: ScoutlyLoadingIndicator())
                  : const Icon(Icons.cancel_outlined, size: 16),
              label: Text(_viewModel.isCancelling
                  ? l10n.cancellingTrip
                  : l10n.cancelBooking),
              variant: AppButtonVariant.secondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _RideDetails extends StatelessWidget {
  const _RideDetails({required this.item, required this.ride});

  final TripItem item;
  final TransferModel ride;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    return _DetailsPage(
      item: item,
      children: [
        if (item.isOpen) ...[
          TaxiRideStatusCard(ride: ride),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: AppButton.icon(
              key: const ValueKey('open-taxi-ride'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => TaxiRideScreen(ride: ride)),
              ),
              icon: const Icon(Icons.map_outlined, size: 16),
              label: Text(l10n.taxiRideDetails),
            ),
          ),
          const SizedBox(height: 16),
        ],
        _DetailLine(Icons.calendar_today_outlined,
            DateTimeUtils.formatDate(item.start, locale: locale)),
        _DetailLine(Icons.trip_origin_rounded,
            '${l10n.transferPickupLabel}: ${ride.pickupLocation}'),
        _DetailLine(Icons.location_on_outlined,
            '${l10n.transferDropoffLabel}: ${ride.dropoffLocation}'),
        _DetailLine(Icons.directions_car_rounded,
            '${l10n.transferVehicleLabel}: ${ride.vehicleType}'),
        _DetailLine(
            Icons.schedule_rounded, l10n.transferMinutes(ride.durationMinutes)),
        _PriceLine(ride.price),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _DetailsPage extends StatelessWidget {
  const _DetailsPage({required this.item, required this.children});

  final TripItem item;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tripDisplayTitle(item, AppLocalizations.of(context)),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(item.subtitle, style: TextStyle(color: context.uiMuted)),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine(this.icon, this.text) : child = null;
  const _DetailLine.of(this.icon, Widget this.child) : text = '';

  final IconData icon;
  final String text;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(icon, size: 16, color: context.uiPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: child ??
                Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}

/// A price in the currency the customer chose to see.
class _PriceLine extends StatelessWidget {
  const _PriceLine(this.amount);

  final double amount;

  @override
  Widget build(BuildContext context) => _DetailLine.of(
        Icons.attach_money_rounded,
        CurrencyAmountText(
          amount: amount,
          decimalDigits: 2,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      );
}
