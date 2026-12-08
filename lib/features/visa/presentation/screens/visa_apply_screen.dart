import 'package:flutter/material.dart';

import '../../../../core/services/api_result.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/visa_application.dart';
import '../../../../core/security/no_screenshot_mixin.dart';

typedef VisaSubmitter = Future<ApiResult<VisaApplication>> Function(
    VisaApplicationRequest request);

/// Libya visa application form. Pops with the created application.
class VisaApplyScreen extends StatefulWidget {
  final VisaSubmitter? submitter;
  final DateTime Function() clock;

  const VisaApplyScreen({
    super.key,
    this.submitter,
    this.clock = DateTime.now,
  });

  @override
  State<VisaApplyScreen> createState() => _VisaApplyScreenState();
}

class _VisaApplyScreenState extends State<VisaApplyScreen>
    with NoScreenshotMixin {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _nationality = TextEditingController();
  final _passport = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _stay = TextEditingController(text: '14');
  DateTime? _dateOfBirth;
  DateTime? _passportExpiry;
  DateTime? _arrival;
  String _purpose = 'tourism';
  bool _submitting = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    final user = ApiService.instance.currentUser;
    if (user != null) {
      _name.text = user.name;
      _email.text = user.email;
      _phone.text = user.phone;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _nationality, _passport, _email, _phone, _stay]) {
      c.dispose();
    }
    super.dispose();
  }

  DateTime get _today {
    final now = widget.clock();
    return DateTime(now.year, now.month, now.day);
  }

  int? get _stayDays => int.tryParse(_stay.text.trim());

  Future<void> _pickDate({
    required DateTime? current,
    required DateTime first,
    required DateTime last,
    required DateTime initial,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) setState(() => onPicked(picked));
  }

  String? _passportExpiryError(AppLocalizations l10n) {
    final expiry = _passportExpiry;
    if (expiry == null) return l10n.visaFieldRequired;
    final arrival = _arrival;
    final stay = _stayDays;
    if (arrival == null || stay == null) return null;
    final leave = arrival.add(Duration(days: stay));
    final minimum = DateTime(leave.year, leave.month + 6, leave.day);
    return expiry.isBefore(minimum) ? l10n.visaPassportValidity : null;
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _submitted = true);
    final formOk = _formKey.currentState?.validate() ?? false;
    if (!formOk ||
        _dateOfBirth == null ||
        _arrival == null ||
        _passportExpiryError(l10n) != null) {
      return;
    }
    setState(() => _submitting = true);
    final request = VisaApplicationRequest(
      fullName: _name.text,
      nationality: _nationality.text,
      dateOfBirth: _dateOfBirth!,
      passportNumber: _passport.text.replaceAll(' ', ''),
      passportExpiry: _passportExpiry!,
      email: _email.text,
      phone: _phone.text,
      arrivalDate: _arrival!,
      stayDays: _stayDays!,
      purpose: _purpose,
    );
    final submit = widget.submitter ?? ApiService.instance.applyForVisa;
    final result = await submit(request);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (result.isFailure || result.data == null) {
      AppSnackbar.error(context, result.errorMessage ?? l10n.genericError);
      return;
    }
    Navigator.of(context).pop(result.data);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final today = _today;
    String? required(String? value) =>
        (value ?? '').trim().isEmpty ? l10n.visaFieldRequired : null;

    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.visaApply)),
      body: Form(
        key: _formKey,
        autovalidateMode: _submitted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _field(_name, l10n.visaFullName, Icons.person_outline_rounded,
                validator: required,
                key: const ValueKey('visa-name'),
                capitalization: TextCapitalization.words),
            _field(_nationality, l10n.visaNationality, Icons.flag_outlined,
                validator: required,
                key: const ValueKey('visa-nationality'),
                capitalization: TextCapitalization.words),
            _dateField(
              label: l10n.visaDateOfBirth,
              value: _dateOfBirth,
              fieldKey: const ValueKey('visa-dob'),
              onTap: () => _pickDate(
                current: _dateOfBirth,
                first: DateTime(today.year - 110),
                last: today.subtract(const Duration(days: 1)),
                initial: DateTime(today.year - 30, today.month, today.day),
                onPicked: (d) => _dateOfBirth = d,
              ),
              error: _submitted && _dateOfBirth == null
                  ? l10n.visaFieldRequired
                  : null,
            ),
            _field(_passport, l10n.visaPassportNumber, Icons.badge_outlined,
                key: const ValueKey('visa-passport'),
                capitalization: TextCapitalization.characters,
                validator: (value) {
              final text = (value ?? '').replaceAll(' ', '');
              if (text.isEmpty) return l10n.visaFieldRequired;
              return RegExp(r'^[A-Za-z0-9]{5,20}$').hasMatch(text)
                  ? null
                  : l10n.visaPassportInvalid;
            }),
            _dateField(
              label: l10n.visaPassportExpiry,
              value: _passportExpiry,
              fieldKey: const ValueKey('visa-passport-expiry'),
              onTap: () => _pickDate(
                current: _passportExpiry,
                first: today,
                last: DateTime(today.year + 15),
                initial: DateTime(today.year + 2, today.month, today.day),
                onPicked: (d) => _passportExpiry = d,
              ),
              error: _submitted ? _passportExpiryError(l10n) : null,
            ),
            _field(_email, l10n.visaEmail, Icons.mail_outline_rounded,
                key: const ValueKey('visa-email'),
                keyboard: TextInputType.emailAddress, validator: (value) {
              final text = (value ?? '').trim();
              if (text.isEmpty) return l10n.visaFieldRequired;
              return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)
                  ? null
                  : l10n.visaEmailInvalid;
            }),
            _field(_phone, l10n.visaPhone, Icons.phone_outlined,
                key: const ValueKey('visa-phone'),
                keyboard: TextInputType.phone,
                validator: required),
            _dateField(
              label: l10n.visaArrivalDate,
              value: _arrival,
              fieldKey: const ValueKey('visa-arrival'),
              onTap: () => _pickDate(
                current: _arrival,
                first: today,
                last: DateTime(today.year + 1, today.month, today.day),
                initial: today.add(const Duration(days: 14)),
                onPicked: (d) => _arrival = d,
              ),
              error: _submitted && _arrival == null
                  ? l10n.visaFieldRequired
                  : null,
            ),
            _field(_stay, l10n.visaStayDays, Icons.event_available_outlined,
                key: const ValueKey('visa-stay'),
                keyboard: TextInputType.number,
                onChanged: (_) => setState(() {}),
                validator: (value) {
                  final days = int.tryParse((value ?? '').trim());
                  return days == null || days < 1 || days > 90
                      ? l10n.visaStayRange
                      : null;
                }),
            const SizedBox(height: 4),
            Text(l10n.visaPurpose,
                style: TextStyle(
                  color: context.uiInk,
                  fontWeight: FontWeight.w700,
                )),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label) in [
                  ('tourism', l10n.visaPurposeTourism),
                  ('business', l10n.visaPurposeBusiness),
                  ('family', l10n.visaPurposeFamily),
                  ('other', l10n.visaPurposeOther),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _purpose == value,
                    onSelected: (_) => setState(() => _purpose = value),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            AppButton(
              key: const ValueKey('visa-submit'),
              onPressed: _submitting ? null : _submit,
              loading: _submitting,
              child: Text(l10n.visaSubmit),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    IconData icon, {
    required String? Function(String?) validator,
    Key? key,
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.none,
    ValueChanged<String>? onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: key,
          controller: controller,
          keyboardType: keyboard,
          textCapitalization: capitalization,
          onChanged: onChanged,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
          ),
          validator: validator,
        ),
      );

  Widget _dateField({
    required String label,
    required DateTime? value,
    required VoidCallback onTap,
    required Key fieldKey,
    String? error,
  }) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        key: fieldKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.calendar_today_outlined),
            errorText: error,
          ),
          child: Text(
            value == null
                ? l10n.visaPickDate
                : MaterialLocalizations.of(context).formatMediumDate(value),
            style: TextStyle(
              color: value == null ? context.uiMuted : context.uiInk,
            ),
          ),
        ),
      ),
    );
  }
}
