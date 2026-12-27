import 'package:flutter/material.dart';

import '../../../../core/services/api_result.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/payment_checkout_screen.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_seat_map.dart';
import '../../../../models/payment_attempt_receipt.dart';
import '../../../../models/travel_package_proposal.dart';
import '../../../flight_booking/logic/flight_checkout_passenger.dart';
import '../../../flight_booking/presentation/screens/flight_seat_map_view.dart';
import '../../../flight_booking/presentation/screens/flight_seat_widgets.dart';
import '../widgets/package_card.dart';
import 'package_confirmed_screen.dart';
import '../../../../core/security/no_screenshot_mixin.dart';

typedef PackageCall = Future<ApiResult<PackageOutcome>> Function(
    Map<String, dynamic> body);
typedef PackagePayer = Future<PaymentAttemptReceipt?> Function(
  BuildContext context, {
  required double amount,
  required String currency,
  required String description,
  required String reference,
});

/// One screen for a Scoutly AI package: summary, traveler details once,
/// seats when there is a flight, one simulated payment, then one booking
/// per service. Passport and payment details are never stored by the app.
class PackageCheckoutScreen extends StatefulWidget {
  final TravelPackageProposal proposal;
  final Future<ApiResult<FlightSeatMap>> Function(String flightId)?
      seatMapLoader;
  final Future<ApiResult<Set<String>>> Function(
      String flightId, List<String> seats)? seatReserver;
  final PackageCall? quoter;
  final PackageCall? confirmer;
  final PackagePayer? payer;

  const PackageCheckoutScreen({
    super.key,
    required this.proposal,
    this.seatMapLoader,
    this.seatReserver,
    this.quoter,
    this.confirmer,
    this.payer,
  });

  @override
  State<PackageCheckoutScreen> createState() => _PackageCheckoutScreenState();
}

class _Traveler {
  final name = TextEditingController();
  final nationality = TextEditingController();
  final passport = TextEditingController();
  DateTime? dateOfBirth;
  DateTime? passportExpiry;

  void dispose() {
    name.dispose();
    nationality.dispose();
    passport.dispose();
  }
}

class _PackageCheckoutScreenState extends State<PackageCheckoutScreen>
    with NoScreenshotMixin {
  final _formKey = GlobalKey<FormState>();
  late TravelPackageProposal _proposal = widget.proposal;
  final _contactName = TextEditingController();
  final _contactEmail = TextEditingController();
  final _contactPhone = TextEditingController();
  final _visaName = TextEditingController();
  final _visaNationality = TextEditingController();
  final List<_Traveler> _travelers = [];
  final Map<String, FlightSeatMap?> _seatMaps = {};
  final Map<String, bool> _seatMapFailed = {};
  final Map<String, Set<String>> _seats = {};
  bool _submitted = false;
  bool _submitting = false;

  List<TravelPackageItem> get _flights => _proposal.flights;
  TravelPackageItem? get _visa => _proposal.itemOfType('visa');

  static String _flightId(TravelPackageItem flight) =>
      '${flight.details['listing_id']}';

  static int _passengers(TravelPackageItem flight) =>
      (flight.details['passengers'] as num?)?.toInt() ?? 1;

  int get _travelerCount => _flights.isEmpty
      ? 0
      : _flights.map(_passengers).reduce((a, b) => a > b ? a : b);

  @override
  void initState() {
    super.initState();
    // Learn whether payments are real, for the simulator note.
    if (ApiService.instance.livePayments.value == null) {
      ApiService.instance.getPaymentMethods();
    }
    final user = ApiService.instance.currentUser;
    if (user != null) {
      _contactName.text = user.name;
      _contactEmail.text = user.email;
      _contactPhone.text = user.phone;
      _visaName.text = user.name;
    }
    for (var i = 0; i < _travelerCount; i++) {
      _travelers.add(_Traveler());
    }
    if (user != null && _travelers.isNotEmpty)
      _travelers.first.name.text = user.name;
    for (final flight in _flights) {
      _seats[_flightId(flight)] = {};
      _loadSeatMap(_flightId(flight));
    }
  }

  @override
  void dispose() {
    for (final c in [
      _contactName,
      _contactEmail,
      _contactPhone,
      _visaName,
      _visaNationality,
    ]) {
      c.dispose();
    }
    for (final traveler in _travelers) {
      traveler.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSeatMap(String flightId) async {
    final loader = widget.seatMapLoader ?? ApiService.instance.getFlightSeatMap;
    final result = await loader(flightId);
    if (!mounted) return;
    setState(() {
      _seatMaps[flightId] = result.data;
      _seatMapFailed[flightId] = result.isFailure || result.data == null;
    });
  }

  /// Extra-legroom seats add the seat fee plus tax, as in the flight flow.
  double get _seatFees {
    var fees = 0.0;
    for (final flight in _flights) {
      final map = _seatMaps[_flightId(flight)];
      if (map == null) continue;
      for (final seat in _seats[_flightId(flight)] ?? const <String>{}) {
        final row = int.tryParse(seat.replaceAll(RegExp(r'[A-Z]'), ''));
        if (row != null && map.extraLegroomRows.contains(row)) {
          fees += map.extraLegroomFee * (1 + map.taxRate);
        }
      }
    }
    return double.parse(fees.toStringAsFixed(2));
  }

  double get _total => _proposal.total + _seatFees;

  void _tapSeat(TravelPackageItem flight, String seat) {
    final id = _flightId(flight);
    final chosen = _seats[id]!;
    setState(() {
      if (chosen.contains(seat)) {
        chosen.remove(seat);
      } else if (chosen.length < _passengers(flight)) {
        chosen.add(seat);
      }
    });
  }

  bool get _seatsComplete => _flights.every(
      (flight) => _seats[_flightId(flight)]!.length == _passengers(flight));

  bool get _travelerDatesComplete => _travelers
      .every((t) => t.dateOfBirth != null && t.passportExpiry != null);

  static String _day(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  List<Map<String, Object?>> _passengerPayload(TravelPackageItem flight) {
    final seats = _seats[_flightId(flight)]!.toList()..sort();
    return [
      for (var i = 0; i < _passengers(flight); i++)
        FlightCheckoutPassenger(
          name: _travelers[i].name.text.trim(),
          dateOfBirth: _day(_travelers[i].dateOfBirth!),
          nationality: _travelers[i].nationality.text.trim(),
          passportNumber: _travelers[i]
              .passport
              .text
              .trim()
              .replaceAll(' ', '')
              .toUpperCase(),
          passportExpiry: _day(_travelers[i].passportExpiry!),
          email: i == 0 ? _contactEmail.text.trim() : '',
          phone: i == 0 ? _contactPhone.text.trim() : '',
          seat: i < seats.length ? seats[i] : null,
        ).toJson(),
    ];
  }

  Future<void> _pay() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _submitted = true);
    final formOk = _formKey.currentState?.validate() ?? false;
    if (!formOk || !_travelerDatesComplete) return;
    if (!_seatsComplete) {
      AppSnackbar.error(context, l10n.packageSeatsMissing);
      return;
    }
    setState(() => _submitting = true);
    try {
      // 1. Live prices first: never take a payment for an outdated price.
      final quote = await (widget.quoter ??
              (body) => ApiService.instance.quotePackage(
                  TravelPackageProposal.tryParse(body['package'])!))(
          {'package': _proposal.toJson()});
      if (!mounted) return;
      if (quote.isFailure || quote.data == null) {
        AppSnackbar.error(context, quote.errorMessage ?? l10n.packageFailed);
        return;
      }
      if (quote.data!.itemUnavailable) {
        AppSnackbar.error(context, l10n.packageItemUnavailable);
        return;
      }
      if (quote.data!.priceChanged) {
        final updated = quote.data!.withLivePrices(_proposal);
        final accepted = await _askNewPrice(updated.total + _seatFees);
        if (!mounted || accepted != true) return;
        setState(() => _proposal = updated);
      }

      // 2. Hold the chosen seats.
      final reserve = widget.seatReserver ??
          (id, seats) => ApiService.instance
              .reserveFlightSeats(flightId: id, seats: seats);
      for (final flight in _flights) {
        final id = _flightId(flight);
        final held = await reserve(id, _seats[id]!.toList()..sort());
        if (!mounted) return;
        if (held.isFailure) {
          AppSnackbar.error(context, held.errorMessage ?? l10n.packageFailed);
          await _releaseSeats();
          await _loadSeatMap(id);
          return;
        }
      }

      // 3. One payment for the whole package.
      final usd = _total;
      final converted = convertPrice(context, usd);
      final currency = converted == null ? 'USD' : userCurrencyCode(context);
      final digits = currencyDecimalDigits(currency);
      final amount = double.parse((converted ?? usd).toStringAsFixed(digits));
      final receipt = await (widget.payer ?? _startPayment)(
        context,
        amount: amount,
        currency: currency,
        description: l10n.packageCardTitle,
        reference: 'package-${_proposal.packageId}',
      );
      if (!mounted) return;
      if (receipt == null || !receipt.paid) {
        await _releaseSeats();
        if (mounted)
          AppSnackbar.error(
              context,
              PaymentCheckoutScreen.unpaidMessage(l10n,
                  otherwise: l10n.packagePaymentNotCompleted));
        return;
      }

      // 4. Book everything at once.
      final body = <String, dynamic>{
        'package': _proposal.toJson(),
        'flights': [
          for (final flight in _flights)
            {
              'listing_id': flight.details['listing_id'],
              'seats': _seats[_flightId(flight)]!.toList()..sort(),
              'passengers': _passengerPayload(flight),
            },
        ],
        if (_visa != null)
          'visa': {
            'applicant_name': _visaName.text.trim(),
            'nationality': _visaNationality.text.trim(),
          },
        if (receipt.attemptId != null) 'payment_attempt_id': receipt.attemptId,
        'booking_currency': currency,
        'booking_display_amount': amount,
        'language': Localizations.localeOf(context).languageCode,
      };
      final confirmed =
          await (widget.confirmer ?? ApiService.instance.confirmPackage)(body);
      if (!mounted) return;
      final outcome = confirmed.data;
      if (confirmed.isFailure || outcome == null || !outcome.ok) {
        await _releaseSeats();
        if (!mounted) return;
        AppSnackbar.error(
          context,
          PaymentCheckoutScreen.bookingFailedMessage(
            l10n,
            outcome?.itemUnavailable == true
                ? l10n.packageItemUnavailable
                : confirmed.errorMessage ?? l10n.packageFailed,
            attemptId: receipt.attemptId,
          ),
        );
        return;
      }
      await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => PackageConfirmedScreen(
          proposal: _proposal,
          result: outcome.body,
          travelers: {
            for (final flight in _flights)
              _flightId(flight): [
                for (final p in _passengerPayload(flight))
                  FlightCheckoutPassenger(
                    name: '${p['name']}',
                    seat: p['seat'] as String?,
                  ),
              ],
          },
          paidAmount: amount,
          paidCurrency: currency,
        ),
      ));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  static Future<PaymentAttemptReceipt?> _startPayment(
    BuildContext context, {
    required double amount,
    required String currency,
    required String description,
    required String reference,
  }) =>
      PaymentCheckoutScreen.start(
        context,
        amountUsd: amount,
        currencyCode: currency,
        description: description,
        referenceId: reference,
      );

  Future<void> _releaseSeats() async {
    if (widget.seatReserver != null) return; // test seam: nothing held
    for (final flight in _flights) {
      await ApiService.instance.releaseFlightSeatReservation(_flightId(flight));
    }
  }

  Future<bool?> _askNewPrice(double total) {
    final l10n = AppLocalizations.of(context);
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.packagePriceChangedTitle),
        content:
            Text(l10n.packagePriceChangedBody(formatPrice(context, total))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child:
                Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel),
          ),
          TextButton(
            key: const ValueKey('package-accept-new-price'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.packageContinue),
          ),
        ],
      ),
    );
  }

  // ── UI ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String? required(String? value) =>
        (value ?? '').trim().isEmpty ? l10n.visaFieldRequired : null;
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.packageCheckoutTitle)),
      body: Form(
        key: _formKey,
        autovalidateMode: _submitted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _section(l10n.packageSummary),
            AppCard(
              child: Column(
                children: [
                  for (final item in _proposal.items)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(PackageCard.iconFor(item.type),
                          color: context.uiPrimary),
                      title: Text(PackageCard.labelFor(l10n, item.type),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(item.summary),
                      trailing: Text(item.price == null
                          ? l10n.packagePriceByPartner
                          : formatPrice(context, item.price!,
                              from: _proposal.currency)),
                    ),
                  if (_seatFees > 0)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.event_seat_rounded,
                          color: context.uiPrimary),
                      title: Text(l10n.packageSeatFees),
                      trailing: Text(formatPrice(context, _seatFees)),
                    ),
                  const Divider(),
                  Row(
                    children: [
                      Text(l10n.packageTotal,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      const Spacer(),
                      Text(formatPrice(context, _total),
                          key: const ValueKey('package-checkout-total'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16)),
                    ],
                  ),
                ],
              ),
            ),
            _section(l10n.packageContact),
            _field(_contactName, l10n.packageFullName, Icons.person_outline,
                required, const ValueKey('package-contact-name')),
            _field(_contactEmail, l10n.visaEmail, Icons.mail_outline, (value) {
              final text = (value ?? '').trim();
              if (text.isEmpty) return l10n.visaFieldRequired;
              return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)
                  ? null
                  : l10n.visaEmailInvalid;
            }, const ValueKey('package-contact-email')),
            _field(_contactPhone, l10n.visaPhone, Icons.phone_outlined,
                required, const ValueKey('package-contact-phone')),
            if (_travelers.isNotEmpty) ...[
              _section(l10n.packageFlightTravelers),
              for (final (index, traveler) in _travelers.indexed)
                AppCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.packageTravelerNumber(index + 1),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      _field(
                          traveler.name,
                          l10n.visaFullName,
                          Icons.person_outline,
                          required,
                          ValueKey('package-traveler-$index-name')),
                      _field(
                          traveler.nationality,
                          l10n.visaNationality,
                          Icons.flag_outlined,
                          required,
                          ValueKey('package-traveler-$index-nationality')),
                      _field(traveler.passport, l10n.visaPassportNumber,
                          Icons.badge_outlined, (value) {
                        final text = (value ?? '').replaceAll(' ', '');
                        if (text.isEmpty) return l10n.visaFieldRequired;
                        return RegExp(r'^[A-Za-z0-9]{5,20}$').hasMatch(text)
                            ? null
                            : l10n.visaPassportInvalid;
                      }, ValueKey('package-traveler-$index-passport')),
                      _dateField(
                        l10n.visaDateOfBirth,
                        traveler.dateOfBirth,
                        ValueKey('package-traveler-$index-dob'),
                        first: DateTime(DateTime.now().year - 110),
                        last: DateTime.now().subtract(const Duration(days: 1)),
                        initial: DateTime(DateTime.now().year - 30),
                        onPicked: (d) => traveler.dateOfBirth = d,
                      ),
                      _dateField(
                        l10n.visaPassportExpiry,
                        traveler.passportExpiry,
                        ValueKey('package-traveler-$index-expiry'),
                        first: DateTime.now(),
                        last: DateTime(DateTime.now().year + 15),
                        initial: DateTime(DateTime.now().year + 3),
                        onPicked: (d) => traveler.passportExpiry = d,
                      ),
                    ],
                  ),
                ),
            ],
            for (final flight in _flights) ..._seatSection(l10n, flight),
            if (_visa != null) ...[
              _section(l10n.packageVisaApplicant),
              Text(l10n.packageVisaNote,
                  style: TextStyle(color: context.uiMuted, fontSize: 12)),
              const SizedBox(height: 8),
              _field(_visaName, l10n.visaFullName, Icons.person_outline,
                  required, const ValueKey('package-visa-name')),
              _field(
                  _visaNationality,
                  l10n.visaNationality,
                  Icons.flag_outlined,
                  required,
                  const ValueKey('package-visa-nationality')),
            ],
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
            const SizedBox(height: 10),
            AppButton(
              key: const ValueKey('package-pay'),
              onPressed: _submitting ? null : _pay,
              loading: _submitting,
              child: Text(l10n.packagePay(formatPrice(context, _total))),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _seatSection(AppLocalizations l10n, TravelPackageItem flight) {
    final id = _flightId(flight);
    final map = _seatMaps[id];
    final chosen = _seats[id]!;
    final cabin = map == null || map.cabins.isEmpty ? null : map.cabins.first;
    return [
      _section(l10n.packageSeatsFor(
          '${flight.details['origin_code']} → ${flight.details['destination_code']}')),
      Text(l10n.packageSeatsHint(_passengers(flight)),
          style: TextStyle(color: context.uiMuted, fontSize: 12)),
      const SizedBox(height: 8),
      if (_seatMapFailed[id] == true)
        Column(children: [
          Text(l10n.packageSeatMapFailed),
          AppButton(
            onPressed: () => _loadSeatMap(id),
            variant: AppButtonVariant.secondary,
            child: Text(l10n.retry),
          ),
        ])
      else if (map == null || cabin == null)
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(
              child: CircularProgressIndicator(color: context.uiPrimary)),
        )
      else ...[
        FlightSeatMapView(
          key: ValueKey('package-seat-map-$id'),
          rows: [for (final c in map.cabins) ...c.rows],
          seatLetters: map.seatLetters,
          extraLegroomRows: map.extraLegroomRows,
          occupiedSeats: map.occupiedSeats,
          selectedSeats: chosen,
          enabled: !_submitting,
          onSeatTap: (seat) => _tapSeat(flight, seat),
        ),
        const SizedBox(height: 10),
        const FlightSeatLegend(),
      ],
    ];
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(title,
            style: TextStyle(
                color: context.uiInk,
                fontSize: 17,
                fontWeight: FontWeight.w800)),
      );

  Widget _field(TextEditingController controller, String label, IconData icon,
          String? Function(String?) validator, Key key) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: key,
          controller: controller,
          decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
          validator: validator,
        ),
      );

  Widget _dateField(
    String label,
    DateTime? value,
    Key key, {
    required DateTime first,
    required DateTime last,
    required DateTime initial,
    required ValueChanged<DateTime> onPicked,
  }) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        key: key,
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value ?? initial,
            firstDate: first,
            lastDate: last,
          );
          if (picked != null) setState(() => onPicked(picked));
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.calendar_today_outlined),
            errorText:
                _submitted && value == null ? l10n.visaFieldRequired : null,
          ),
          child: Text(value == null
              ? l10n.visaPickDate
              : MaterialLocalizations.of(context).formatMediumDate(value)),
        ),
      ),
    );
  }
}
