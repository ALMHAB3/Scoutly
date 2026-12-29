import 'package:flutter/material.dart';

import '../../../../global_widgets/payment_checkout_screen.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/customer_request.dart';
import '../../../../models/travel_package_model.dart';
import '../widgets/request_widgets.dart';

/// Asks for a ready-made trip. The administrator approves or rejects it, so
/// nothing is paid here and no passport is asked for.
class TripRequestScreen extends StatefulWidget {
  const TripRequestScreen({super.key, required this.package});

  final TravelPackage package;

  @override
  State<TripRequestScreen> createState() => _TripRequestScreenState();
}

class _TripRequestScreenState extends State<TripRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _note = TextEditingController();
  late final _phone =
      TextEditingController(text: ApiService.instance.currentUser?.phone);
  DateTime? _start;
  int _travelers = 1;
  bool _checked = false;
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final valid = _formKey.currentState!.validate();
    setState(() {
      _checked = true;
      _error = null;
    });
    if (!valid || _start == null) return;
    setState(() => _sending = true);
    final result = await ApiService.instance.requestTrip(
      offerId: widget.package.id,
      startDate: _start!,
      travelers: _travelers,
      phone: _phone.text.trim(),
      note: _note.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _sent = result.isSuccess;
      _error = result.isSuccess
          ? null
          : result.errorMessage ?? AppLocalizations.of(context).genericError;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final package = widget.package;
    final title =
        package.displayTitle(Localizations.localeOf(context).languageCode);
    final today = DateUtils.dateOnly(DateTime.now());
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.tripRequestTitle)),
      body: _sent
          ? AppEmptyState(
              icon: Icons.mark_email_read_outlined,
              title: l10n.tripRequestSent,
              body: l10n.tripRequestSentBody,
              actions: [
                AppButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                          builder: (_) => const MyTripRequestsScreen())),
                  child: Text(l10n.tripRequestsMine),
                ),
              ],
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 20,
                      height: 1.4,
                      fontWeight: FontWeight.w800,
                      color: context.uiInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.hotelNightsSummary(package.durationNights),
                    style: TextStyle(fontSize: 14, color: context.uiMuted),
                  ),
                  const SizedBox(height: 16),
                  AppCard(
                    padding: const EdgeInsets.all(16),
                    shadow: false,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 22, color: context.uiPrimary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.tripRequestPayLater,
                                style: TextStyle(
                                    fontSize: 16,
                                    height: 1.5,
                                    fontWeight: FontWeight.w800,
                                    color: context.uiInk),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.tripRequestNoPassport,
                                style: TextStyle(
                                    fontSize: 14,
                                    height: 1.6,
                                    color: context.uiInk),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  RequestDateField(
                    key: const ValueKey('trip-request-date'),
                    label: l10n.tripRequestStart,
                    value: _start,
                    first: today,
                    last: today.add(const Duration(days: 365)),
                    error: _checked && _start == null
                        ? l10n.visaFieldRequired
                        : null,
                    onPicked: (date) => setState(() => _start = date),
                  ),
                  AppCounter(
                    label: l10n.tripRequestTravelers,
                    icon: Icons.people_outline_rounded,
                    value: _travelers,
                    min: 1,
                    max: 20,
                    onChanged: (value) => setState(() => _travelers = value),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('trip-request-phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: l10n.visaPhone,
                      prefixIcon: const Icon(Icons.phone_outlined),
                    ),
                    validator: (value) =>
                        RegExp(r'^\+?[0-9 ()-]{6,32}$').hasMatch(value!.trim())
                            ? null
                            : l10n.tripRequestPhoneInvalid,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _note,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 500,
                    decoration:
                        InputDecoration(labelText: l10n.tripRequestNote),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                          child: Text(l10n.tripRequestTotal,
                              style: TextStyle(
                                  fontSize: 15, color: context.uiMuted))),
                      const SizedBox(width: 12),
                      Text(
                        formatPrice(
                            context, package.totalPricePerPerson * _travelers),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: context.uiInk,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_error != null) ...[
                    Text(_error!,
                        style:
                            TextStyle(fontSize: 14, color: context.uiDanger)),
                    const SizedBox(height: 12),
                  ],
                  AppButton(
                    key: const ValueKey('trip-request-send'),
                    onPressed: _send,
                    loading: _sending,
                    child: Text(l10n.requestSend),
                  ),
                ],
              ),
            ),
    );
  }
}

/// The trips the customer asked for and what was decided.
class MyTripRequestsScreen extends StatelessWidget {
  const MyTripRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.tripRequestsMine)),
      body: RequestList<TripRequest>(
        loader: ApiService.instance.getTripRequests,
        icon: Icons.luggage_outlined,
        emptyTitle: l10n.tripRequestsEmptyTitle,
        emptyBody: l10n.tripRequestsEmptyBody,
        itemBuilder: (item, reload) => TripRequestCard(
          request: item,
          actions: item.payable
              ? _PayButton(request: item, onChanged: reload)
              : null,
        ),
      ),
    );
  }
}

/// Pays for an approved request and shows it as paid.
class _PayButton extends StatefulWidget {
  const _PayButton({required this.request, required this.onChanged});

  final TripRequest request;
  final Future<void> Function() onChanged;

  @override
  State<_PayButton> createState() => _PayButtonState();
}

class _PayButtonState extends State<_PayButton> {
  bool _paying = false;

  Future<void> _pay() async {
    if (_paying) return;
    setState(() => _paying = true);
    await _settle();
    if (mounted) setState(() => _paying = false);
  }

  Future<void> _settle() async {
    final l10n = AppLocalizations.of(context);
    final api = ApiService.instance;
    final request = widget.request;
    // An earlier payment may have gone through without the app knowing.
    var settled = await api.payTripRequest(request.id);
    if (!mounted) return;
    int? attemptId;
    if (settled.data == false) {
      final converted = convertPrice(context, request.total);
      final currency = converted == null ? 'USD' : userCurrencyCode(context);
      final receipt = await PaymentCheckoutScreen.start(
        context,
        amountUsd: double.parse((converted ?? request.total)
            .toStringAsFixed(currencyDecimalDigits(currency))),
        currencyCode: currency,
        description:
            request.displayTitle(Localizations.localeOf(context).languageCode),
        referenceId: 'trip-request-${request.id}',
        tripRequestId: request.id,
      );
      if (!mounted) return;
      if (receipt == null || !receipt.paid) {
        AppSnackbar.error(context, PaymentCheckoutScreen.unpaidMessage(l10n));
        return;
      }
      attemptId = receipt.attemptId;
      settled = await api.payTripRequest(request.id, attemptId: attemptId);
      if (!mounted) return;
    }
    if (settled.data != true) {
      AppSnackbar.error(
          context,
          PaymentCheckoutScreen.bookingFailedMessage(l10n, settled.errorMessage,
              attemptId: attemptId));
      return;
    }
    AppSnackbar.success(context, l10n.tripRequestPaidBody);
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => AppButton(
        key: ValueKey('trip-request-pay-${widget.request.id}'),
        onPressed: _pay,
        loading: _paying,
        child: Text(AppLocalizations.of(context).tripRequestPayNow),
      );
}

class TripRequestCard extends StatelessWidget {
  const TripRequestCard({super.key, required this.request, this.actions});

  final TripRequest request;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return RequestCard(
      title: request.displayTitle(Localizations.localeOf(context).languageCode),
      request: request,
      details: [
        (
          l10n.requestCustomer,
          [request.customerName, request.customerEmail]
              .where((text) => text.isNotEmpty)
              .join(' · ')
        ),
        (
          l10n.passportTitle,
          switch (request.passportStatus) {
            'none' => l10n.requestPassportNone,
            'pending' => l10n.visaStatusPending,
            'approved' => l10n.visaStatusApproved,
            'rejected' => l10n.visaStatusRejected,
            _ => '',
          }
        ),
        (
          l10n.tripRequestStart,
          '${requestDate(context, request.startDate)} · '
              '${l10n.hotelNightsSummary(request.durationNights)}'
        ),
        (l10n.tripRequestTravelers, '${request.travelers}'),
        (l10n.tripRequestTotal, formatPrice(context, request.total)),
        (
          l10n.taxiPaidLabel,
          request.isPaid
              ? formatCurrencyAmount(request.paidAmount, request.paidCurrency,
                  locale: Localizations.localeOf(context).languageCode)
              : ''
        ),
        // Kept left to right inside Arabic text.
        (l10n.visaPhone, '\u2066${request.phone}\u2069'),
        (l10n.tripRequestNoteLabel, request.note),
      ],
      actions: actions,
    );
  }
}
