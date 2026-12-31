import 'visa_countries.dart';

/// The countries of a passport: Libya, whose citizens need no visa, and those
/// of the visa form.
final List<VisaCountry> passportCountries = List.unmodifiable([
  const VisaCountry('LY', 'ليبيا', 'Libya'),
  ...visaCountries,
]);

/// What a passport of [country] stores: its English name in the letters and
/// signs that the server takes.
String nationalityOf(VisaCountry country) => country.en
    .replaceAll('&', 'and')
    .replaceAll('’', "'")
    .replaceAll(RegExp(r'\s*\([^)]*\)'), '');

/// Null for a text that names none of them: customers typed their nationality
/// in earlier versions.
VisaCountry? countryOfNationality(String text) {
  final name = text.trim().toLowerCase();
  for (final country in passportCountries) {
    if (country.ar == name ||
        country.en.toLowerCase() == name ||
        nationalityOf(country).toLowerCase() == name) {
      return country;
    }
  }
  return null;
}

/// A stored nationality in the language of the app.
String nationalityLabel(String text, {required bool isArabic}) {
  final country = countryOfNationality(text);
  if (country == null) return text;
  return isArabic ? country.ar : country.en;
}
