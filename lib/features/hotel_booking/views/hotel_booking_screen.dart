import 'package:flutter/material.dart';

import '../../../core/booking/booking_desk.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/utils/price_format.dart';
import '../../../global_widgets/booking_checkout.dart';
import '../../payment/views/widgets/payment_methods_card.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/hotel_model.dart';
import '../../../models/hotel_search.dart';
import '../view_models/hotel_booking_view_model.dart';
import 'hotel_booking_confirmed_screen.dart';
import 'hotel_labels.dart';
import 'widgets/hotel_widgets.dart';

/// "Booking & Payment" for a hotel: the stay, price details and Pay
/// (same design as the car booking screen). Charged in the profile currency.
class HotelBookingScreen extends StatefulWidget {
  const HotelBookingScreen({
    super.key,
    required this.hotel,
    required this.params,
    this.create = HotelBookingViewModel.new,
  });

  final HotelModel hotel;
  final HotelSearchParams params;
  final HotelBookingViewModel Function(
      HotelModel hotel, HotelSearchParams params) create;

  @override
  State<HotelBookingScreen> createState() => _HotelBookingScreenState();
}

class _HotelBookingScreenState extends State<HotelBookingScreen> {
  late final _viewModel = widget.create(widget.hotel, widget.params);

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  String get _amountText => formatCurrencyAmount(
        _viewModel.charge.amount,
        _viewModel.charge.currency,
        locale: Localizations.localeOf(context).languageCode,
      );

  Future<void> _pay() async {
    final l10n = AppLocalizations.of(context);
    final paidText = _amountText;
    final result = await _viewModel.book(
      checkout: checkoutFrom(context),
      confirmedTitle: l10n.notifBookingConfirmedTitle,
      saving: savingOverlay(context,
          title: l10n.hotelBookingInProgress, subtitle: widget.hotel.name),
    );
    if (result == null || !mounted) return;
    if (result.outcome != BookingOutcome.booked) {
      return showBookingProblem(context, result, soldOut: l10n.hotelSoldOut);
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => HotelBookingConfirmedScreen(
          hotel: widget.hotel,
          params: widget.params,
          reference: result.reference,
          paidText: paidText,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final labels = HotelLabels(AppLocalizations.of(context));
    final hotel = widget.hotel;
    final params = widget.params;
    final pricing = _viewModel.price;
    final totalText = _amountText;
    String money(double amount) =>
        formatPrice(context, amount, from: hotel.priceCurrencyCode);

    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(
        backgroundColor: context.uiPageBackground,
        surfaceTintColor: AppColors.transparent,
        centerTitle: true,
        title: Text(
          labels.bookingPayment,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: context.uiInk,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: HotelPhoto(
                        hotel: hotel,
                        height: 76,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hotel.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: context.uiInk,
                            ),
                          ),
                          const SizedBox(height: 4),
                          HotelNightlyPrice(
                            hotel: hotel,
                            labels: labels,
                            fontSize: 15,
                          ),
                          const SizedBox(height: 6),
                          HotelProviderLine(hotel: hotel, labels: labels),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: context.uiBorder),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _Stop(
                          title: labels.checkIn,
                          value: labels.weekdayDate(params.checkIn),
                          icon: Icons.login_rounded,
                        ),
                      ),
                      VerticalDivider(width: 1, color: context.uiBorder),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _Stop(
                          title: labels.checkOut,
                          value: labels.weekdayDate(params.checkOut),
                          icon: Icons.logout_rounded,
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: context.uiBorder),
                _Stop(
                  title: labels.yourStay,
                  value:
                      labels.stay(params.nights, params.rooms, params.guests),
                  icon: Icons.bed_rounded,
                ),
                if (hotel.address.isNotEmpty)
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined,
                          size: 15, color: context.uiMuted),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          hotel.address,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.uiMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Heading(labels.priceDetails),
                const SizedBox(height: 10),
                _PriceRow(
                  labels.nightsLine(
                      money(hotel.pricePerNight), params.nights, params.rooms),
                  money(pricing.subtotal),
                ),
                _PriceRow(
                  labels.taxes(hotel.taxAndFeesPercentage),
                  money(pricing.taxAndFees),
                ),
                const SizedBox(height: 6),
                Divider(height: 1, color: context.uiBorder),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        labels.totalAmount,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: context.uiInk,
                        ),
                      ),
                    ),
                    Text(
                      totalText,
                      key: const ValueKey('hotel-total'),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                        color: context.uiPrimary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          PaymentMethodsCard(
            title: labels.paymentMethod,
            cardTitle: labels.cardPayment,
            cardNote: labels.cardPaymentNote,
            secureNote: labels.secureNote,
          ),
        ],
      ),
      bottomNavigationBar: Container(
        color: context.uiSurface,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            child: AppButton.label(
              key: const ValueKey('hotel-pay'),
              text: labels.pay(totalText),
              loading: _viewModel.isBooking,
              onPressed: _pay,
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: context.uiInk,
        ),
      );
}

class _Stop extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _Stop({required this.title, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontSize: 12, color: context.uiMuted)),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(icon, size: 16, color: context.uiPrimary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    value,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: context.uiInk,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
}

class _PriceRow extends StatelessWidget {
  final String label;
  final String value;
  const _PriceRow(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 13, color: context.uiMuted),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: context.uiInk,
              ),
            ),
          ],
        ),
      );
}
