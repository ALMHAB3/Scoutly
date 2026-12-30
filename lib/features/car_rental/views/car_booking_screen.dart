import 'package:flutter/material.dart';

import '../../../core/booking/booking_desk.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/utils/price_format.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/booking_checkout.dart';
import '../../payment/views/widgets/payment_methods_card.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/car_model.dart';
import '../../../models/car_search.dart';
import '../view_models/car_booking_view_model.dart';
import 'car_booking_confirmed_screen.dart';
import 'car_labels.dart';
import 'widgets/car_widgets.dart';

/// "Booking & Payment": order summary, price details and Pay.
class CarBookingScreen extends StatefulWidget {
  const CarBookingScreen({
    super.key,
    required this.car,
    required this.params,
    this.create = CarBookingViewModel.new,
  });

  final CarModel car;
  final CarSearchParams params;
  final CarBookingViewModel Function(CarModel car, CarSearchParams params)
      create;

  @override
  State<CarBookingScreen> createState() => _CarBookingScreenState();
}

class _CarBookingScreenState extends State<CarBookingScreen> {
  late final _viewModel = widget.create(widget.car, widget.params);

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

  Future<void> _changePickup() async {
    final picked = await pickCarDateTime(
      context,
      initial: _viewModel.params.pickupDate,
      first: DateTime.now(),
    );
    if (picked != null && mounted) _viewModel.setPickup(picked);
  }

  Future<void> _changeReturn() async {
    final labels = CarLabels(AppLocalizations.of(context));
    final picked = await pickCarDateTime(
      context,
      initial: _viewModel.params.returnDate,
      first: _viewModel.params.pickupDate,
    );
    if (picked == null || !mounted) return;
    if (!_viewModel.setReturn(picked)) {
      AppSnackbar.error(context, labels.dropoffAfterPickup);
    }
  }

  Future<void> _pay() async {
    final l10n = AppLocalizations.of(context);
    final paidText = _amountText;
    final result = await _viewModel.book(
      checkout: checkoutFrom(context),
      confirmedTitle: l10n.notifBookingConfirmedTitle,
      saving: savingOverlay(context,
          title: l10n.hotelBookingInProgress, subtitle: _viewModel.name),
    );
    if (result == null || !mounted) return;
    if (result.outcome != BookingOutcome.booked) {
      return showBookingProblem(context, result, soldOut: l10n.carSoldOut);
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => CarBookingConfirmedScreen(
          car: _viewModel.car,
          params: _viewModel.params,
          reference: result.reference,
          pickupLocation: _viewModel.pickupPlace,
          paidText: paidText,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final labels = CarLabels(AppLocalizations.of(context));
    final car = _viewModel.car;
    final totalText = _amountText;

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
                      child: CarPhoto(
                        car: car,
                        height: 72,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _viewModel.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: context.uiInk,
                            ),
                          ),
                          const SizedBox(height: 4),
                          CarDailyPrice(
                            car: car,
                            labels: labels,
                            fontSize: 15,
                          ),
                          const SizedBox(height: 6),
                          CarProviderLine(car: car, labels: labels),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: context.uiBorder),
                _Stop(
                  title: labels.pickup,
                  date: labels.dateTime(_viewModel.params.pickupDate),
                  place: _viewModel.pickupPlace,
                  changeLabel: labels.changeTime,
                  onTap: _viewModel.isBooking ? null : _changePickup,
                ),
                Divider(height: 1, color: context.uiBorder),
                _Stop(
                  title: labels.dropoff,
                  date: labels.dateTime(_viewModel.params.returnDate),
                  place: _viewModel.pickupPlace,
                  changeLabel: labels.changeTime,
                  onTap: _viewModel.isBooking ? null : _changeReturn,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _priceDetails(context, labels, totalText),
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
              key: const ValueKey('car-pay'),
              text: labels.pay(totalText),
              loading: _viewModel.isBooking,
              onPressed: _pay,
            ),
          ),
        ),
      ),
    );
  }

  Widget _priceDetails(
      BuildContext context, CarLabels labels, String totalText) {
    final pricing = _viewModel.price;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Heading(labels.priceDetails),
          const SizedBox(height: 10),
          _PriceRow(
            labels.daysLine(
              formatPrice(context, pricing.pricePerDay),
              pricing.numberOfDays,
            ),
            formatPrice(context, pricing.subtotal),
          ),
          _PriceRow(
            labels.insurance,
            formatPrice(context, pricing.insuranceFee),
          ),
          _PriceRow(
            labels.l10n.carServiceFee,
            formatPrice(context, pricing.serviceFee),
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
                key: const ValueKey('car-total'),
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
  final String date;
  final String place;
  final String changeLabel;
  final VoidCallback? onTap;

  const _Stop({
    required this.title,
    required this.date,
    required this.place,
    required this.changeLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$title $date, $place. $changeLabel',
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: 12, color: context.uiMuted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        date,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: context.uiInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        place,
                        style:
                            TextStyle(fontSize: 12.5, color: context.uiMuted),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.edit_calendar_outlined,
                  size: 20,
                  color: context.uiPrimary,
                ),
              ],
            ),
          ),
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
