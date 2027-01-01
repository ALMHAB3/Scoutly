import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/passport_countries.dart';
import '../../../../global_widgets/nationality_field.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_checkout_passenger.dart';
import '../../view_models/flight_traveler.dart';
import '../flight_labels.dart';
import 'flight_checkout_widgets.dart';

typedef FlightFieldKey = GlobalKey<FormFieldState<String>>;

/// The form of a traveler, or what is in it. The fields stay in the tree while
/// the card is closed, so that they keep what they say about mistakes.
class FlightTravelerCard extends StatefulWidget {
  const FlightTravelerCard({
    super.key,
    required this.number,
    required this.traveler,
    required this.enabled,
    required this.keyOf,
    required this.problemOf,
    required this.onChanged,
    required this.onToggle,
    this.onUseSavedPassport,
  });

  final int number;
  final FlightTraveler traveler;
  final bool enabled;
  final FlightFieldKey Function(TravelerField) keyOf;
  final TravelerProblem? Function(TravelerField) problemOf;
  final ValueChanged<FlightCheckoutPassenger> onChanged;
  final VoidCallback onToggle;

  /// Null when there is nothing else to fill in.
  final VoidCallback? onUseSavedPassport;

  @override
  State<FlightTravelerCard> createState() => _FlightTravelerCardState();
}

class _FlightTravelerCardState extends State<FlightTravelerCard> {
  FlightCheckoutPassenger get _details => widget.traveler.details;

  late final _controllers = {
    for (final field in TravelerField.values)
      if (field != TravelerField.gender)
        field: TextEditingController(text: _textOf(field)),
  };

  String _textOf(TravelerField field) => switch (field) {
        TravelerField.name => _details.name,
        TravelerField.dateOfBirth => _details.dateOfBirth,
        TravelerField.gender => _details.gender,
        TravelerField.nationality => _details.nationality,
        TravelerField.passport => _details.passportNumber,
        TravelerField.issuingCountry => _details.passportIssuingCountry,
        TravelerField.passportExpiry => _details.passportExpiry,
        TravelerField.email => _details.email,
        TravelerField.phone => _details.phone,
      };

  void _change(TravelerField field, String text) =>
      widget.onChanged(switch (field) {
        TravelerField.name => _details.copyWith(name: text),
        TravelerField.dateOfBirth => _details.copyWith(dateOfBirth: text),
        TravelerField.gender => _details.copyWith(gender: text),
        TravelerField.nationality => _details.copyWith(nationality: text),
        TravelerField.passport => _details.copyWith(passportNumber: text),
        TravelerField.issuingCountry =>
          _details.copyWith(passportIssuingCountry: text),
        TravelerField.passportExpiry => _details.copyWith(passportExpiry: text),
        TravelerField.email => _details.copyWith(email: text),
        TravelerField.phone => _details.copyWith(phone: text),
      });

  /// The code of the country comes with the nationality.
  void _chooseNationality(String nationality) =>
      widget.onChanged(_details.copyWith(
        nationality: nationality,
        passportIssuingCountry: countryOfNationality(nationality)?.iso,
      ));

  /// What was filled in for the customer comes into the fields. Not while the
  /// page is built, because the form listens to them.
  @override
  void didUpdateWidget(FlightTravelerCard old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controllers.forEach((field, controller) {
        final text = _textOf(field);
        if (controller.text != text) controller.text = text;
      });
    });
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validate(TravelerField field) {
    final problem = widget.problemOf(field);
    return problem == null
        ? null
        : CheckoutLabels(AppLocalizations.of(context))
            .problem(problem, widget.traveler.type);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = CheckoutLabels(l10n);
    final traveler = widget.traveler, details = traveler.details;
    final enabled = widget.enabled;
    final onUseSavedDetails = widget.onUseSavedPassport;
    final name = details.name.trim();
    return CheckoutPanel(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                    color: context.uiTint, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Text('${widget.number}',
                    style: TextStyle(
                        color: context.uiPrimary, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        labels.travellerOfType(
                            widget.number - 1, labels.typeLabel(traveler.type)),
                        style: TextStyle(color: context.uiMuted, fontSize: 12)),
                    Text(
                      name.isEmpty ? labels.nameLabel : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: context.uiInk,
                          fontSize: 14,
                          fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              AppButton(
                onPressed: enabled ? widget.onToggle : null,
                child: Text(traveler.isOpen ? l10n.done : l10n.edit,
                    style: TextStyle(
                        color: context.uiPrimary, fontWeight: FontWeight.w700)),
                variant: AppButtonVariant.text,
              ),
            ],
          ),
          if (!traveler.isOpen && onUseSavedDetails != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: enabled ? onUseSavedDetails : null,
                icon: const Icon(Icons.password_outlined),
                label: Text(l10n.useSavedPassportData),
              ),
            ),
          if (!traveler.isOpen) ...[
            const Divider(height: 18),
            CheckoutTwoColumnValues(
              firstLabel: labels.dateOfBirth,
              firstValue: details.dateOfBirth,
              secondLabel: labels.nationality,
              secondValue: nationalityLabel(details.nationality,
                  isArabic: l10n.localeName.startsWith('ar')),
            ),
            const SizedBox(height: 12),
            CheckoutTwoColumnValues(
              firstLabel: labels.gender,
              firstValue: labels.genderLabel(details.gender),
              secondLabel: labels.passportIssuingCountry,
              secondValue: details.passportIssuingCountry,
            ),
            const SizedBox(height: 12),
            CheckoutTwoColumnValues(
              firstLabel: labels.passportNumber,
              firstValue: checkoutMaskPassport(details.passportNumber),
              secondLabel: labels.passportExpiry,
              secondValue: details.passportExpiry,
            ),
            if (details.email.isNotEmpty || details.phone.isNotEmpty) ...[
              const Divider(height: 20),
              CheckoutValueLine(label: l10n.emailLabel, value: details.email),
              CheckoutValueLine(
                  label: l10n.phoneLabel,
                  value: details.phone,
                  textDirection: TextDirection.ltr),
            ],
          ],
          Offstage(
            offstage: !traveler.isOpen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 20),
                if (onUseSavedDetails != null) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: enabled ? onUseSavedDetails : null,
                      icon: const Icon(Icons.password_outlined),
                      label: Text(l10n.useSavedPassportData),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                _field(
                  TravelerField.name,
                  label: labels.passportFullName,
                  icon: Icons.person_outline_rounded,
                  capitalization: TextCapitalization.words,
                ),
                _dateField(
                  TravelerField.dateOfBirth,
                  label: labels.dateOfBirth,
                  firstDate: DateTime(1900),
                  lastDate: DateTime.now(),
                  // Suggested start date for the picker, by age category.
                  initial: switch (traveler.type) {
                    FlightTravelerType.adult =>
                      DateTime(DateTime.now().year - 30),
                    FlightTravelerType.child =>
                      DateTime(DateTime.now().year - 6),
                    FlightTravelerType.infant =>
                      DateTime.now().subtract(const Duration(days: 180)),
                  },
                ),
                _genderField(labels),
                _nationalityField(labels),
                _field(
                  TravelerField.passport,
                  label: labels.passportNumber,
                  icon: Icons.badge_outlined,
                  capitalization: TextCapitalization.characters,
                  formatters: [
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                    LengthLimitingTextInputFormatter(20),
                  ],
                ),
                _field(
                  TravelerField.issuingCountry,
                  label: labels.passportIssuingCountry,
                  icon: Icons.flag_outlined,
                  capitalization: TextCapitalization.characters,
                  formatters: [
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z]')),
                    LengthLimitingTextInputFormatter(2),
                  ],
                ),
                _dateField(
                  TravelerField.passportExpiry,
                  label: labels.passportExpiry,
                  firstDate: DateTime.now(),
                  lastDate: DateTime(DateTime.now().year + 20),
                  initial: DateTime(DateTime.now().year + 5),
                ),
                _field(
                  TravelerField.email,
                  label: l10n.emailLabel,
                  icon: Icons.mail_outline_rounded,
                  keyboardType: TextInputType.emailAddress,
                ),
                _field(
                  TravelerField.phone,
                  label: l10n.phoneLabel,
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _genderField(CheckoutLabels labels) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: DropdownButtonFormField<String>(
          key: widget.keyOf(TravelerField.gender),
          initialValue: _details.gender.isEmpty ? null : _details.gender,
          items: [
            for (final gender in const ['M', 'F'])
              DropdownMenuItem(
                  value: gender, child: Text(labels.genderLabel(gender))),
          ],
          onChanged: widget.enabled
              ? (value) {
                  if (value != null) _change(TravelerField.gender, value);
                }
              : null,
          validator: (_) => _validate(TravelerField.gender),
          decoration: checkoutInputDecoration(
            context,
            labels.gender,
            Icons.person_pin_outlined,
          ).copyWith(errorMaxLines: 2),
        ),
      );

  Widget _nationalityField(CheckoutLabels labels) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: NationalityField(
          key: widget.keyOf(TravelerField.nationality),
          controller: _controllers[TravelerField.nationality]!,
          enabled: widget.enabled,
          onChanged: _chooseNationality,
          validator: (_) => _validate(TravelerField.nationality),
          decoration: checkoutInputDecoration(
            context,
            labels.nationality,
            Icons.public_rounded,
          ).copyWith(errorMaxLines: 2),
        ),
      );

  Widget _field(
    TravelerField field, {
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    TextCapitalization capitalization = TextCapitalization.none,
    List<TextInputFormatter>? formatters,
    TextDirection? textDirection,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: TextFormField(
          key: widget.keyOf(field),
          controller: _controllers[field],
          enabled: widget.enabled,
          keyboardType: keyboardType,
          textDirection: textDirection,
          textCapitalization: capitalization,
          inputFormatters: formatters,
          onChanged: (text) => _change(field, text),
          validator: (_) => _validate(field),
          decoration: checkoutInputDecoration(context, label, icon)
              .copyWith(errorMaxLines: 2),
        ),
      );

  Widget _dateField(
    TravelerField field, {
    required String label,
    required DateTime firstDate,
    required DateTime lastDate,
    required DateTime initial,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: TextFormField(
          key: widget.keyOf(field),
          controller: _controllers[field],
          enabled: widget.enabled,
          readOnly: true,
          validator: (_) => _validate(field),
          onTap: () => _pickDate(field, firstDate, lastDate, initial),
          decoration: checkoutInputDecoration(
            context,
            label,
            Icons.calendar_today_outlined,
          ).copyWith(
            suffixIcon: const Icon(Icons.expand_more_rounded),
            errorMaxLines: 2,
          ),
        ),
      );

  Future<void> _pickDate(TravelerField field, DateTime first, DateTime last,
      DateTime initial) async {
    final current = DateTime.tryParse(_textOf(field)) ?? initial;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(first)
          ? first
          : current.isAfter(last)
              ? last
              : current,
      firstDate: first,
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    final day = '${picked.year.toString().padLeft(4, '0')}-'
        '${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
    _controllers[field]!.text = day;
    _change(field, day);
    // Tells at once when the day does not fit.
    widget.keyOf(field).currentState?.validate();
  }
}
