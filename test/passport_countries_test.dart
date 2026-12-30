import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/constants/passport_countries.dart';
import 'package:scoutly/core/constants/visa_countries.dart';

void main() {
  test('passports are of the countries of the visa form and of Libya', () {
    expect(passportCountries.first.iso, 'LY');
    expect(passportCountries.skip(1), visaCountries);
  });

  test('the server takes every nationality', () {
    // The rule of PassportProfileController.
    final rule = RegExp(r"^[\p{L}][\p{L} .'-]{1,59}$", unicode: true);
    for (final country in passportCountries) {
      final text = nationalityOf(country);
      expect(text, matches(rule));
      expect(countryOfNationality(text)?.iso, country.iso);
    }
  });

  test('a stored nationality is shown in the language of the app', () {
    expect(nationalityLabel('Libya', isArabic: true), 'ليبيا');
    expect(nationalityLabel('ليبيا', isArabic: false), 'Libya');
    expect(nationalityLabel('Bosnia and Herzegovina', isArabic: false),
        'Bosnia & Herzegovina');
    expect(countryOfNationality(' libya ')?.iso, 'LY');
    // Typed in an earlier version.
    expect(nationalityLabel('Libyan', isArabic: true), 'Libyan');
    expect(nationalityLabel('', isArabic: true), '');
  });
}
