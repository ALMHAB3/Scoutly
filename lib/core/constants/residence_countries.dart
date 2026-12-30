import 'visa_countries.dart';

/// Countries the applicant can live in.
///
/// Unlike the nationality list, this offers every country, Libya included, so
/// a Libyan passport holder living abroad can still state where they reside.
final List<VisaCountry> residenceCountries = List<VisaCountry>.unmodifiable(
  <VisaCountry>[
    ...visaCountries,
    const VisaCountry('LY', 'ليبيا', 'Libya'),
  ]..sort((a, b) => a.en.toLowerCase().compareTo(b.en.toLowerCase())),
);

VisaCountry? residenceCountryByIso(String? iso) {
  if (iso == null) return null;
  for (final country in residenceCountries) {
    if (country.iso == iso) return country;
  }
  return null;
}
