import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/constants/app_colors.dart';
import '../core/security/no_screenshot_mixin.dart';
import '../core/services/api_service.dart';
import '../core/utils/money_format.dart';
import '../l10n/app_localizations.dart';
import '../models/payment_attempt_receipt.dart';
import '../models/payment_method_option.dart';
import '../models/payment_session.dart';
import 'app_snackbar.dart';
import 'ui/ui.dart';

/// "+218 91 363 2323", "00218…", "91…" → "0913632323".
String normalizeLibyanMobile(String raw) {
  var digits = raw.replaceAll(RegExp(r'[\s\-()]'), '');
  if (digits.startsWith('+')) digits = digits.substring(1);
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('218')) digits = '0${digits.substring(3)}';
  if (digits.length == 9 && digits.startsWith('9')) digits = '0$digits';
  return digits;
}

/// Same rules as the gateway: Sadad is Libyana (091/093), Edfaali is
/// Almadar (091–096).
bool isValidWalletMobile(String methodId, String raw) {
  final mobile = normalizeLibyanMobile(raw);
  return methodId == 'sadad'
      ? RegExp(r'^09[13][0-9]{7}$').hasMatch(mobile)
      : RegExp(r'^09[1-6][0-9]{7}$').hasMatch(mobile);
}

/// Bank card number for Yusr Pay (National Commercial Bank) and Masrafi Pay
/// (Jumhouria Bank), as DPAY checks it: 7, 9 or 10 digits, and a 9-digit
/// number starts with the bank's prefix (33 NCB, 11 Jumhouria).
bool isValidBankWalletCard(String methodId, String raw) {
  final card = raw.replaceAll(RegExp(r'[\s\-]'), '');
  final prefix = switch (methodId) {
    'yusr_pay' => '33',
    'masrafi_pay' => '11',
    _ => null,
  };
  if (prefix == null || !RegExp(r'^(\d{7}|\d{9}|\d{10})$').hasMatch(card)) {
    return false;
  }
  return card.length != 9 || card.startsWith(prefix);
}

/// Pays with a Libyan mobile wallet through the payment gateway (Plutu):
/// the customer enters the wallet's mobile number (and, for Sadad, the
/// account holder's birth year), receives a code by SMS and confirms it.
/// Yusr Pay and Masrafi Pay (through DPAY) take the bank card number instead.
/// Pops with the server's receipt once the payment went through.
class WalletPaymentScreen extends StatefulWidget {
  final PaymentMethodOption method;
  final double amount;
  final String currencyCode;
  final String description;
  final String referenceId;

  const WalletPaymentScreen({
    super.key,
    required this.method,
    required this.amount,
    required this.currencyCode,
    required this.description,
    required this.referenceId,
  });

  @override
  State<WalletPaymentScreen> createState() => _WalletPaymentScreenState();
}

class _WalletPaymentScreenState extends State<WalletPaymentScreen>
    with NoScreenshotMixin {
  final _formKey = GlobalKey<FormState>();
  final _mobile = TextEditingController();
  final _card = TextEditingController();
  final _birthYear = TextEditingController();
  final _code = TextEditingController();
  PaymentSession? _session;
  bool _busy = false;

  @override
  void dispose() {
    _mobile.dispose();
    _card.dispose();
    _birthYear.dispose();
    _code.dispose();
    super.dispose();
  }

  int get _otpLength =>
      _session?.otpLength ??
      widget.method.otpLength ??
      (widget.method.id == 'sadad' ? 6 : 4);

  bool get _byCard => widget.method.needsCardNumber;

  /// Bank wallets have no fixed code length (the length is only a hint).
  RegExp get _codePattern =>
      _byCard ? RegExp(r'^[0-9]{4,8}$') : RegExp('^[0-9]{$_otpLength}\$');

  Future<void> _sendCode() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    final result = await ApiService.instance.createPaymentCheckout(
      amountUsd: widget.amount,
      currencyCode: widget.currencyCode,
      description: widget.description,
      referenceId: widget.referenceId,
      paymentMethod: widget.method.id,
      mobileNumber: _byCard ? null : normalizeLibyanMobile(_mobile.text),
      cardNumber: _byCard ? _card.text.replaceAll(RegExp(r'[\s\-]'), '') : null,
      birthYear: widget.method.needsBirthYear
          ? int.tryParse(_birthYear.text.trim())
          : null,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    final session = result.data;
    if (session == null || session.flow != PaymentFlow.otp) {
      AppSnackbar.error(context, _checkoutError(result.errorMessage));
      return;
    }
    _code.clear();
    setState(() => _session = session);
  }

  String _checkoutError(String? message) {
    final l10n = AppLocalizations.of(context);
    return switch (message) {
      'INVALID_MOBILE_NUMBER' => l10n.paymentInvalidMobile,
      'INVALID_BIRTH_YEAR' => l10n.paymentInvalidBirthYear,
      'INVALID_CARD_NUMBER' => l10n.paymentInvalidCardNumber,
      final text? when text.trim().isNotEmpty => text,
      _ => l10n.paymentNotCompleted,
    };
  }

  Future<void> _confirm() async {
    final session = _session;
    if (_busy || session == null) return;
    final code = _code.text.trim();
    if (!_codePattern.hasMatch(code)) {
      AppSnackbar.error(
          context, AppLocalizations.of(context).paymentInvalidOtp);
      return;
    }
    setState(() => _busy = true);
    final result =
        await ApiService.instance.confirmPayment(session.sessionId, code);
    if (!mounted) return;
    setState(() => _busy = false);
    final receipt = result.data;
    if (receipt != null && receipt.paid) {
      Navigator.pop<PaymentAttemptReceipt>(context, receipt);
      return;
    }
    AppSnackbar.error(context, AppLocalizations.of(context).paymentOtpRejected);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final locale = Localizations.localeOf(context).languageCode;
    final session = _session;
    final charged = session?.amount != null
        ? formatBookingCurrencyAmount(
            session!.amount!, session.currencyCode ?? 'LYD', locale: locale)
        : formatBookingCurrencyAmount(widget.amount, widget.currencyCode,
            locale: locale);

    return Scaffold(
      appBar: AppBar(title: Text(widget.method.name(arabic))),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                    child: Icon(widget.method.icon, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.description,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(l10n.paymentChargeAmount(charged),
                            key: const Key('wallet-charge-amount'),
                            style: const TextStyle(
                                color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (session == null) ..._numberStep(l10n) else ..._codeStep(l10n),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _numberStep(AppLocalizations l10n) {
    final latestYear = DateTime.now().year - 12;
    return [
      Text(
        switch (widget.method.id) {
          'sadad' => l10n.paymentSadadHint,
          'yusr_pay' => l10n.paymentYusrPayHint,
          'masrafi_pay' => l10n.paymentMasrafiPayHint,
          _ => l10n.paymentEdfaaliHint,
        },
        style: const TextStyle(color: AppColors.textSecondary, height: 1.5),
      ),
      const SizedBox(height: 20),
      if (_byCard)
        TextFormField(
          key: const Key('wallet-card-number'),
          controller: _card,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          decoration: InputDecoration(
            labelText: l10n.paymentCardNumberLabel,
            hintText:
                widget.method.id == 'yusr_pay' ? '33XXXXXXX' : '11XXXXXXX',
            prefixIcon: const Icon(Icons.credit_card_rounded),
          ),
          validator: (value) =>
              isValidBankWalletCard(widget.method.id, value ?? '')
                  ? null
                  : l10n.paymentInvalidCardNumber,
        )
      else
        TextFormField(
          key: const Key('wallet-mobile'),
          controller: _mobile,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          autofillHints: const [AutofillHints.telephoneNumber],
          decoration: InputDecoration(
            labelText: l10n.paymentMobileNumberLabel,
            hintText: widget.method.id == 'sadad' ? '091XXXXXXX' : '092XXXXXXX',
            prefixIcon: const Icon(Icons.phone_iphone_rounded),
          ),
          validator: (value) =>
              isValidWalletMobile(widget.method.id, value ?? '')
                  ? null
                  : l10n.paymentInvalidMobile,
        ),
      if (widget.method.needsBirthYear) ...[
        const SizedBox(height: 14),
        TextFormField(
          key: const Key('wallet-birth-year'),
          controller: _birthYear,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          decoration: InputDecoration(
            labelText: l10n.paymentBirthYearLabel,
            hintText: '1990',
            prefixIcon: const Icon(Icons.cake_outlined),
          ),
          validator: (value) {
            final year = int.tryParse((value ?? '').trim());
            return year != null && year >= 1940 && year <= latestYear
                ? null
                : l10n.paymentInvalidBirthYear;
          },
        ),
      ],
      const SizedBox(height: 28),
      AppButton(
        key: const Key('wallet-send-code'),
        onPressed: _busy ? null : _sendCode,
        loading: _busy,
        child: Text(l10n.paymentSendCode),
      ),
    ];
  }

  List<Widget> _codeStep(AppLocalizations l10n) {
    return [
      Text(l10n.paymentOtpTitle,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      const SizedBox(height: 6),
      Text(
        _byCard
            ? l10n.paymentOtpSentByBank
            : l10n.paymentOtpSent(
                _otpLength, normalizeLibyanMobile(_mobile.text)),
        style: const TextStyle(color: AppColors.textSecondary),
      ),
      const SizedBox(height: 20),
      TextField(
        key: const Key('wallet-otp'),
        controller: _code,
        autofocus: true,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        autofillHints: const [AutofillHints.oneTimeCode],
        style: const TextStyle(
            fontSize: 26, letterSpacing: 10, fontWeight: FontWeight.w700),
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(_byCard ? 8 : _otpLength),
        ],
        decoration: InputDecoration(hintText: '•' * _otpLength),
        onSubmitted: (_) => _confirm(),
      ),
      const SizedBox(height: 28),
      AppButton(
        key: const Key('wallet-confirm'),
        onPressed: _busy ? null : _confirm,
        loading: _busy,
        child: Text(l10n.paymentConfirmPay),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: _busy ? null : () => setState(() => _session = null),
        child:
            Text(_byCard ? l10n.paymentChangeCard : l10n.paymentChangeNumber),
      ),
    ];
  }
}
