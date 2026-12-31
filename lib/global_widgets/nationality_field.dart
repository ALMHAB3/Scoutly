import 'package:flutter/material.dart';

import '../core/constants/passport_countries.dart';
import '../core/constants/visa_countries.dart';
import '../l10n/app_localizations.dart';
import 'country_picker.dart';

/// The nationality of a passport, chosen from a list that can be searched.
/// [controller] holds what is stored ([nationalityOf]). The list is
/// [passportCountries] when [countries] is null.
class NationalityField extends FormField<String> {
  NationalityField({
    super.key,
    required TextEditingController controller,
    required InputDecoration decoration,
    ValueChanged<String>? onChanged,
    FormFieldValidator<String>? validator,
    List<VisaCountry>? countries,
    super.enabled,
  }) : super(
          initialValue: controller.text,
          validator:
              validator == null ? null : (_) => validator(controller.text),
          builder: (field) => ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, text, _) {
              final country = countryOfNationality(text.text);
              return InkWell(
                onTap: enabled
                    ? () async {
                        final l10n = AppLocalizations.of(context);
                        final iso = await showCountryPicker(
                          context,
                          selectedIso: country?.iso,
                          title: l10n.visaNationality,
                          searchHint: l10n.visaNationality,
                          noResultsLabel: l10n.noResults,
                          countries: countries ?? passportCountries,
                        );
                        if (iso == null || !field.mounted) return;
                        final chosen = nationalityOf(
                            passportCountries.firstWhere((c) => c.iso == iso));
                        controller.text = chosen;
                        field.didChange(chosen);
                        onChanged?.call(chosen);
                      }
                    : null,
                child: InputDecorator(
                  isEmpty: text.text.isEmpty,
                  decoration: decoration.copyWith(
                    enabled: enabled,
                    errorText: field.errorText,
                    suffixIcon: const Icon(Icons.arrow_drop_down),
                  ),
                  child: Text(
                    country == null
                        ? text.text
                        : '${country.ar} (${country.en})',
                    style: Theme.of(context).textTheme.bodyLarge,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              );
            },
          ),
        );
}
