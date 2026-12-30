import '../../l10n/app_localizations.dart';
import '../../models/attraction_model.dart';

/// A city name in the app's language. Flights and trips arrive from the
/// server with English city names; this maps the ones the app knows and
/// keeps any other name as it came.
String localizedCityName(String city, AppLocalizations l10n) =>
    switch (city.trim().toLowerCase()) {
      'tripoli' => l10n.cityTripoli,
      'misrata' || 'misurata' => l10n.cityMisrata,
      'benghazi' => l10n.cityBenghazi,
      'sebha' || 'sabha' => l10n.citySebha,
      'al bayda' || 'bayda' || 'al-bayda' => l10n.cityAlBayda,
      'tobruk' => l10n.cityTobruk,
      'sirte' => l10n.citySirte,
      'khoms' || 'al khums' => l10n.cityKhoms,
      'ghat' => l10n.cityGhat,
      'kufra' => l10n.cityKufra,
      'cairo' => l10n.cityCairo,
      'dubai' => l10n.cityDubai,
      'istanbul' => l10n.cityIstanbul,
      'jeddah' => l10n.cityJeddah,
      'bali' => l10n.cityBali,
      'male' || 'malé' => l10n.cityMale,
      'tunis' => l10n.cityTunis,
      'jakarta' => l10n.cityJakarta,
      _ => AttractionModel.localizedCityName(city, l10n.localeName),
    };

/// The city of a well-known airport in the app's language, else null.
String? airportCityName(String code, AppLocalizations l10n) =>
    switch (code.toUpperCase()) {
      'MJI' => l10n.cityTripoli,
      'MRA' => l10n.cityMisrata,
      'BEN' => l10n.cityBenghazi,
      'SEB' => l10n.citySebha,
      'CAI' => l10n.cityCairo,
      'DXB' => l10n.cityDubai,
      'IST' => l10n.cityIstanbul,
      'JED' => l10n.cityJeddah,
      'DPS' => l10n.cityBali,
      'MLE' => l10n.cityMale,
      'TUN' => l10n.cityTunis,
      'CGK' => l10n.cityJakarta,
      _ => null,
    };
