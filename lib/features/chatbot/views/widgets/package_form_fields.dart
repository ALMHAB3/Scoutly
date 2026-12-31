import 'package:flutter/material.dart';

import '../../../../core/constants/visa_countries.dart';
import '../../../../global_widgets/nationality_field.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// The heading of a part of the page.
class PackageHeading extends StatelessWidget {
  const PackageHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(title,
            style: TextStyle(
                color: context.uiInk,
                fontSize: 17,
                fontWeight: FontWeight.w800)),
      );
}

/// A field that has to be filled in; [isRight] may check what is typed and
/// [problem] tells what is wrong with it.
class PackageTextField extends StatelessWidget {
  const PackageTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.isRight,
    this.problem,
    this.textDirection,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool Function(String text)? isRight;
  final String? problem;

  /// Of what is typed; the one of the language when null.
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          textDirection: textDirection,
          decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
          validator: (value) {
            final text = (value ?? '').trim();
            if (text.isEmpty) {
              return AppLocalizations.of(context).visaFieldRequired;
            }
            return isRight?.call(text) ?? true ? null : problem;
          },
        ),
      );
}

class PackageNationalityField extends StatelessWidget {
  const PackageNationalityField({
    super.key,
    required this.controller,
    this.countries,
  });

  final TextEditingController controller;

  /// Those of passports when null.
  final List<VisaCountry>? countries;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NationalityField(
        controller: controller,
        countries: countries,
        decoration: InputDecoration(
          labelText: l10n.visaNationality,
          prefixIcon: const Icon(Icons.flag_outlined),
        ),
        validator: (text) =>
            text!.trim().isEmpty ? l10n.visaFieldRequired : null,
      ),
    );
  }
}

/// A day that is picked in a calendar between [first] and [last].
class PackageDateField extends StatelessWidget {
  const PackageDateField({
    super.key,
    required this.label,
    required this.value,
    required this.isChecked,
    required this.first,
    required this.last,
    required this.initial,
    required this.onPicked,
  });

  final String label;
  final DateTime? value;

  /// Whether a missing day is told.
  final bool isChecked;
  final DateTime first;
  final DateTime last;

  /// The day the calendar opens on when there is none yet.
  final DateTime initial;
  final ValueChanged<DateTime> onPicked;

  Future<void> _pick(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final day = value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _pick(context),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.calendar_today_outlined),
            errorText: isChecked && day == null ? l10n.visaFieldRequired : null,
          ),
          child: Text(day == null
              ? l10n.visaPickDate
              : MaterialLocalizations.of(context).formatMediumDate(day)),
        ),
      ),
    );
  }
}
