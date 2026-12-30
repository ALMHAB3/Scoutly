import 'package:flutter/material.dart';

import '../../../core/constants/residence_countries.dart';
import '../../../core/constants/visa_countries.dart';
import '../../../core/constants/visa_types.dart';
import '../../../core/security/no_screenshot_mixin.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../view_models/visa_form_view_model.dart';
import '../../../global_widgets/country_picker.dart';

/// Libya visa application form. Pops with the created application.
class VisaApplyScreen extends StatefulWidget {
  const VisaApplyScreen({super.key, this.create = VisaFormViewModel.new});

  final VisaFormViewModel Function() create;

  @override
  State<VisaApplyScreen> createState() => _VisaApplyScreenState();
}

class _VisaApplyScreenState extends State<VisaApplyScreen>
    with NoScreenshotMixin {
  late final _viewModel = widget.create();
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _passport = TextEditingController();
  final _email = TextEditingController();
  late final _phone = TextEditingController(text: _viewModel.phone);
  final _stay = TextEditingController(text: '14');

  @override
  void dispose() {
    for (final c in [_name, _passport, _email, _phone, _stay]) {
      c.dispose();
    }
    _viewModel.dispose();
    super.dispose();
  }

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
    if (picked != null && mounted) onPicked(picked);
  }

  Future<void> _submit() async {
    // Shows what is wrong beside each field; the view model decides.
    _formKey.currentState!.validate();
    final result = await _viewModel.send(
      fullName: _name.text,
      passportNumber: _passport.text,
      email: _email.text,
      phone: _phone.text,
      stayDays: _stay.text,
    );
    if (result == null || !mounted) return;
    if (result.data == null) {
      AppSnackbar.error(context,
          result.errorMessage ?? AppLocalizations.of(context).genericError);
      return;
    }
    Navigator.of(context).pop(result.data);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final form = _viewModel;
    final today = form.today;

    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.visaApply)),
      body: Form(
        key: _formKey,
        autovalidateMode: form.wasChecked
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _field(VisaField.fullName, _name, l10n.visaFullName,
                Icons.person_outline_rounded,
                key: const ValueKey('visa-name'),
                capitalization: TextCapitalization.words),
            _nationalityField(l10n),
            _residenceField(l10n),
            _dateField(
              label: l10n.visaDateOfBirth,
              value: form.born,
              fieldKey: const ValueKey('visa-dob'),
              onTap: () => _pickDate(
                current: form.born,
                first: DateTime(today.year - 110),
                last: today.subtract(const Duration(days: 1)),
                initial: DateTime(today.year - 30, today.month, today.day),
                onPicked: (date) => form.born = date,
              ),
              error: form.bornMissing ? l10n.visaFieldRequired : null,
            ),
            _field(VisaField.passportNumber, _passport, l10n.visaPassportNumber,
                Icons.badge_outlined,
                key: const ValueKey('visa-passport'),
                capitalization: TextCapitalization.characters),
            _dateField(
              label: l10n.visaPassportExpiry,
              value: form.expiry,
              fieldKey: const ValueKey('visa-passport-expiry'),
              onTap: () => _pickDate(
                current: form.expiry,
                first: today,
                last: DateTime(today.year + 15),
                initial: DateTime(today.year + 2, today.month, today.day),
                onPicked: (date) => form.expiry = date,
              ),
              error: switch (form.expiryProblem) {
                ExpiryProblem.missing => l10n.visaFieldRequired,
                ExpiryProblem.tooSoon => l10n.visaPassportValidity,
                null => null,
              },
              helper: l10n.visaPassportValidityHint,
            ),
            _field(VisaField.email, _email, l10n.visaEmail,
                Icons.mail_outline_rounded,
                key: const ValueKey('visa-email'),
                keyboard: TextInputType.emailAddress),
            _field(
                VisaField.phone, _phone, l10n.visaPhone, Icons.phone_outlined,
                textDirection: TextDirection.ltr,
                key: const ValueKey('visa-phone'),
                keyboard: TextInputType.phone),
            _dateField(
              label: l10n.visaArrivalDate,
              value: form.arrival,
              fieldKey: const ValueKey('visa-arrival'),
              onTap: () => _pickDate(
                current: form.arrival,
                first: today,
                last: DateTime(today.year + 1, today.month, today.day),
                initial: today.add(const Duration(days: 14)),
                onPicked: (date) => form.arrival = date,
              ),
              error: form.arrivalMissing ? l10n.visaFieldRequired : null,
            ),
            _field(VisaField.stayDays, _stay, l10n.visaStayDays,
                Icons.numbers_outlined,
                key: const ValueKey('visa-stay'),
                keyboard: TextInputType.number),
            _visaTypeField(l10n),
            _referralField(l10n),
            const SizedBox(height: 24),
            AppButton(
              key: const ValueKey('visa-submit'),
              onPressed: form.isSending ? null : _submit,
              loading: form.isSending,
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
        initialValue: _viewModel.residence,
        builder: (field) {
          final selected =
              field.value == null ? null : residenceCountryByIso(field.value!);
          return InkWell(
            onTap: () async {
              final iso = await showCountryPicker(
                context,
                selectedIso: field.value,
                title: l10n.visaResidence,
                searchHint: l10n.visaResidence,
                noResultsLabel: l10n.noResults,
                countries: residenceCountries,
              );
              if (iso != null) {
                field.didChange(iso);
                _viewModel.residence = iso;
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
            value: _viewModel.visaType,
            items: [
              for (final code in visaTypeCodes)
                DropdownMenuItem<String>(
                  value: code,
                  child: Text(_visaTypeLabel(l10n, code)),
                ),
            ],
            onChanged: (value) {
              if (value != null) _viewModel.visaType = value;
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
        onChanged: (value) => _viewModel.referral = value,
      ),
    );
  }

  Widget _nationalityField(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FormField<String>(
        key: const ValueKey('visa-nationality'),
        initialValue: _viewModel.nationality,
        validator: (v) => v == null ? l10n.visaFieldRequired : null,
        builder: (field) {
          final selected =
              field.value == null ? null : visaCountryByIso(field.value!);
          return InkWell(
            onTap: () async {
              final iso = await showCountryPicker(
                context,
                selectedIso: field.value,
                title: l10n.visaNationality,
                searchHint: l10n.visaNationality,
                noResultsLabel: l10n.noResults,
              );
              if (iso != null) {
                field.didChange(iso);
                _viewModel.nationality = iso;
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
    VisaField kind,
    TextEditingController controller,
    String label,
    IconData icon, {
    Key? key,
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.none,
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
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
          ),
          validator: (value) => _problem(kind, value ?? ''),
        ),
      );

  String? _problem(VisaField kind, String value) {
    final l10n = AppLocalizations.of(context);
    return switch (kind.problem(value)) {
      null => null,
      VisaFieldProblem.missing => l10n.visaFieldRequired,
      VisaFieldProblem.invalid => switch (kind) {
          VisaField.passportNumber => l10n.visaPassportInvalid,
          VisaField.email => l10n.visaEmailInvalid,
          VisaField.stayDays => l10n.visaStayRange,
          _ => l10n.errorCheckInput,
        },
    };
  }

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
