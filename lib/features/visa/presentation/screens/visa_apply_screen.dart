import 'package:flutter/material.dart';

import '../../../../core/services/api_result.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/visa_application.dart';
import '../../data/visa_countries.dart';
import '../../../../core/security/no_screenshot_mixin.dart';
import '../widgets/country_search_picker.dart';
import '../../data/residence_countries.dart';
import '../../data/visa_types.dart';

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
  String? _nationalityIso;
  String? _residenceIso;
  final _passport = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _stay = TextEditingController(text: '14');
  DateTime? _dateOfBirth;
  DateTime? _passportExpiry;
  DateTime? _arrival;
  String _visaType = defaultVisaType;
  String _referralReference = '';
  bool _submitting = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    final user = ApiService.instance.currentUser;
    if (user != null) {
      _phone.text = user.phone;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _passport, _email, _phone, _stay]) {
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
    if (arrival == null) return null;
    final minimum = DateTime(arrival.year, arrival.month + 6, arrival.day);
    return expiry.isBefore(minimum) ? l10n.visaPassportValidity : null;
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _submitted = true);
    final formOk = _formKey.currentState?.validate() ?? false;
    if (!formOk ||
        _nationalityIso == null ||
        _dateOfBirth == null ||
        _arrival == null ||
        _passportExpiryError(l10n) != null) {
      return;
    }
    setState(() => _submitting = true);
    final request = VisaApplicationRequest(
      fullName: _name.text,
        nationality: visaCountryByIso(_nationalityIso)?.en ?? '',
      residence: residenceCountryByIso(_residenceIso)?.en,
      dateOfBirth: _dateOfBirth!,
      passportNumber: _passport.text.replaceAll(' ', ''),
      passportExpiry: _passportExpiry!,
      email: _email.text,
      phone: _phone.text,
      arrivalDate: _arrival!,
      stayDays: _stayDays!,
      visaType: _visaType,
      referralReference: _referralReference.isEmpty ? null : _referralReference,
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
            _nationalityField(l10n),
            _residenceField(l10n),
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
              helper: l10n.visaPassportValidityHint,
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
                textDirection: TextDirection.ltr,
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
            _field(_stay, l10n.visaStayDays, Icons.numbers_outlined,
                key: const ValueKey('visa-stay'),
                keyboard: TextInputType.number,
                onChanged: (_) => setState(() {}),
                validator: (value) {
                  final days = int.tryParse((value ?? '').trim());
                  return days == null || days < 1 || days > 365
                      ? l10n.visaStayRange
                      : null;
                }),
        _visaTypeField(l10n),
        _referralField(l10n),

        const SizedBox(height: 24),
        AppButton(
        key: const ValueKey("visa-submit"),
        onPressed: _submitting ? null : _submit,
        loading: _submitting,
        child: Text(l10n.visaSubmit),
        ),
          ],
        ),
      ),
    );
  }

  Widget _residenceField(AppLocalizations l10n) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FormField<String>(
        key: const ValueKey('visa-residence'),
        initialValue: _residenceIso,
        builder: (field) {
          final selected =
              field.value == null ? null : residenceCountryByIso(field.value!);
          return InkWell(
            onTap: () async {
              final iso = await showVisaCountryPicker(
                context,
                selectedIso: field.value,
                title: l10n.visaResidence,
                searchHint: l10n.visaResidence,
                noResultsLabel: l10n.noResults,
                countries: residenceCountries,
              );
              if (iso != null) {
                field.didChange(iso);
                setState(() => _residenceIso = iso);
              }
            },
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: l10n.visaResidence,
                prefixIcon: const Icon(Icons.home_outlined),
                errorText: field.errorText,
              ),
              child: Text(
                selected == null
                    ? l10n.visaResidenceHint
                    : (isArabic ? selected.ar : selected.en),
              ),
            ),
          );
        },
      ),
    );
  }

  String _visaTypeLabel(AppLocalizations l10n, String code) {
    final labels = <String, String>{
      'visit_single': l10n.visaTypeVisitSingle,
      'family_reunification': l10n.visaTypeFamilyReunification,
      'work': l10n.visaTypeWork,
      'business_single_1m': l10n.visaTypeBusinessSingle1m,
      'single_3m': l10n.visaTypeSingle3m,
      'multiple_6m': l10n.visaTypeMultiple6m,
      'multiple_12m': l10n.visaTypeMultiple12m,
    };
    return labels[code] ?? l10n.visaTypeVisitSingle;
  }

  Widget _visaTypeField(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: l10n.visaType,
          prefixIcon: const Icon(Icons.assignment_outlined),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            key: const ValueKey('visa-type'),
            isExpanded: true,
            value: _visaType,
            items: [
              for (final code in visaTypeCodes)
                DropdownMenuItem<String>(
                  value: code,
                  child: Text(_visaTypeLabel(l10n, code)),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _visaType = value);
            },
          ),
        ),
      ),
    );
  }

  Widget _referralField(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        key: const ValueKey('visa-referral'),
        decoration: InputDecoration(
          labelText: l10n.visaReferral,
          helperText: l10n.visaReferralHint,
          prefixIcon: const Icon(Icons.badge_outlined),
        ),
        onChanged: (value) => _referralReference = value.trim(),
      ),
    );
  }

  Widget _nationalityField(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FormField<String>(
        key: const ValueKey('visa-nationality'),
        initialValue: _nationalityIso,
        validator: (v) => v == null ? l10n.visaFieldRequired : null,
        builder: (field) {
          final selected =
              field.value == null ? null : visaCountryByIso(field.value!);
          return InkWell(
            onTap: () async {
              final iso = await showVisaCountryPicker(
                context,
                selectedIso: field.value,
                title: l10n.visaNationality,
                searchHint: l10n.visaNationality,
                noResultsLabel: l10n.noResults,
              );
              if (iso != null) {
                field.didChange(iso);
                setState(() => _nationalityIso = iso);
              }
            },
            child: InputDecorator(
              isEmpty: selected == null,
              decoration: InputDecoration(
                labelText: l10n.visaNationality,
                prefixIcon: const Icon(Icons.flag_outlined),
                suffixIcon: const Icon(Icons.arrow_drop_down),
                errorText: field.errorText,
              ),
              child: Text(
                selected == null ? '' : '${selected.ar} (${selected.en})',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          );
        },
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
    TextDirection? textDirection,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: key,
          controller: controller,
          keyboardType: keyboard,
          textCapitalization: capitalization,
          textDirection: textDirection,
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
    String? helper,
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
            helperText: helper,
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
