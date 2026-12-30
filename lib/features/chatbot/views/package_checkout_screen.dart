import 'package:flutter/material.dart';

import '../../../core/booking/booking_desk.dart';
import '../../../core/security/no_screenshot_mixin.dart';
import '../../../core/utils/price_format.dart';
import '../../../core/utils/validators.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/booking_checkout.dart';
import '../../../global_widgets/payment_checkout_screen.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/travel_package_proposal.dart';
import '../view_models/package_checkout_view_model.dart';
import 'package_confirmed_screen.dart';
import 'widgets/package_form_fields.dart';
import 'widgets/package_seats_section.dart';
import 'widgets/package_summary_card.dart';
import 'widgets/package_traveler_card.dart';

/// Everything that is needed to book a package of Scoutly AI, on one page.
class PackageCheckoutScreen extends StatefulWidget {
  const PackageCheckoutScreen({
    super.key,
    required this.proposal,
    this.create = PackageCheckoutViewModel.new,
    this.checkout,
  });

  final TravelPackageProposal proposal;
  final PackageCheckoutViewModel Function(TravelPackageProposal proposal)
      create;

  /// Tests pay without the payment page.
  final Checkout? checkout;

  @override
  State<PackageCheckoutScreen> createState() => _PackageCheckoutScreenState();
}

class _PackageCheckoutScreenState extends State<PackageCheckoutScreen>
    with NoScreenshotMixin {
  late final _viewModel = widget.create(widget.proposal);
  final _form = GlobalKey<FormState>();
  late final _customer = _viewModel.customer;
  late final _name = TextEditingController(text: _customer?.name);
  late final _email = TextEditingController(text: _customer?.email);
  late final _phone = TextEditingController(text: _customer?.phone);
  late final _visaName = TextEditingController(text: _customer?.name);
  final _visaNationality = TextEditingController();
  late final _travelers = [
    for (final (i, _) in _viewModel.travelers.indexed)
      PackageTravelerText(name: i == 0 ? _customer?.name : null),
  ];

  @override
  void dispose() {
    for (final text in [_name, _email, _phone, _visaName, _visaNationality]) {
      text.dispose();
    }
    for (final traveler in _travelers) {
      traveler.dispose();
    }
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    final hasDates = _viewModel.check();
    final isFilledIn = _form.currentState?.validate() ?? false;
    if (!isFilledIn || !hasDates) return;
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final payment = await _viewModel.pay(
      (
        email: _email.text,
        phone: _phone.text,
        travelers: [
          for (final traveler in _travelers)
            (
              name: traveler.name.text,
              nationality: traveler.nationality.text,
              passport: traveler.passport.text,
            ),
        ],
        visaName: _visaName.text,
        visaNationality: _visaNationality.text,
      ),
      acceptPrice: _acceptPrice,
      checkout: widget.checkout ?? checkoutFrom(context),
      title: l10n.packageCardTitle,
      language: Localizations.localeOf(context).languageCode,
    );
    if (payment.receipt case final receipt?) {
      final page = MaterialPageRoute<void>(
          builder: (_) => PackageConfirmedScreen(receipt: receipt));
      if (mounted) {
        navigator.pushReplacement(page);
      } else if (navigator.mounted) {
        navigator.push(page);
      }
    } else if (mounted) {
      final problem = _problem(l10n, payment);
      if (problem != null) AppSnackbar.error(context, problem);
    }
  }

  String? _problem(AppLocalizations l10n, PackagePayment payment) =>
      switch (payment.outcome) {
        PackagePaymentOutcome.booked ||
        PackagePaymentOutcome.busy ||
        PackagePaymentOutcome.priceRefused =>
          null,
        PackagePaymentOutcome.seatsMissing => l10n.packageSeatsMissing,
        PackagePaymentOutcome.unpaid => PaymentCheckoutScreen.unpaidMessage(
            l10n,
            otherwise: l10n.packagePaymentNotCompleted),
        PackagePaymentOutcome.unavailable =>
          PaymentCheckoutScreen.bookingFailedMessage(
              l10n, l10n.packageItemUnavailable,
              attemptId: payment.attemptId),
        PackagePaymentOutcome.failed =>
          PaymentCheckoutScreen.bookingFailedMessage(
              l10n, payment.error ?? l10n.packageFailed,
              attemptId: payment.attemptId),
      };

  Future<bool> _acceptPrice(double total) async {
    if (!mounted) return false;
    final l10n = AppLocalizations.of(context);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.packagePriceChangedTitle),
        content:
            Text(l10n.packagePriceChangedBody(formatPrice(context, total))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            key: const ValueKey('package-accept-new-price'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.packageContinue),
          ),
        ],
      ),
    );
    return accepted ?? false;
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.packageCheckoutTitle)),
      body: Form(
        key: _form,
        autovalidateMode: _viewModel.hasSubmitted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            // One child, so that fields out of sight are checked as well.
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _parts(l10n),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _parts(AppLocalizations l10n) => [
        PackageHeading(l10n.packageSummary),
        PackageSummaryCard(viewModel: _viewModel),
        PackageHeading(l10n.packageContact),
        PackageTextField(
          key: const ValueKey('package-contact-name'),
          controller: _name,
          label: l10n.packageFullName,
          icon: Icons.person_outline,
        ),
        PackageTextField(
          key: const ValueKey('package-contact-email'),
          controller: _email,
          label: l10n.visaEmail,
          icon: Icons.mail_outline,
          isRight: Validators.isEmail,
          problem: l10n.visaEmailInvalid,
        ),
        PackageTextField(
          key: const ValueKey('package-contact-phone'),
          controller: _phone,
          label: l10n.visaPhone,
          icon: Icons.phone_outlined,
          textDirection: TextDirection.ltr,
        ),
        if (_travelers.isNotEmpty) PackageHeading(l10n.packageFlightTravelers),
        for (final (i, traveler) in _travelers.indexed)
          PackageTravelerCard(index: i, viewModel: _viewModel, text: traveler),
        for (final flight in _viewModel.flights)
          PackageSeatsSection(flight: flight, viewModel: _viewModel),
        if (_viewModel.visa != null) ...[
          PackageHeading(l10n.packageVisaApplicant),
          Text(l10n.packageVisaNote,
              style: TextStyle(color: context.uiMuted, fontSize: 12)),
          const SizedBox(height: 8),
          PackageTextField(
            key: const ValueKey('package-visa-name'),
            controller: _visaName,
            label: l10n.visaFullName,
            icon: Icons.person_outline,
          ),
          PackageTextField(
            key: const ValueKey('package-visa-nationality'),
            controller: _visaNationality,
            label: l10n.visaNationality,
            icon: Icons.flag_outlined,
          ),
        ],
        const SizedBox(height: 8),
        if (_viewModel.isSimulated)
          Text(l10n.packageSimulatedPayment,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.uiMuted, fontSize: 12)),
        const SizedBox(height: 10),
        AppButton(
          key: const ValueKey('package-pay'),
          onPressed: _viewModel.isPaying ? null : _pay,
          loading: _viewModel.isPaying,
          child: Text(l10n.packagePay(formatPrice(context, _viewModel.total))),
        ),
      ];
}
