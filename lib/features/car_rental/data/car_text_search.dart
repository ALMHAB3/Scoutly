import '../../../models/attraction_model.dart';
import '../../../models/car_model.dart';
import '../../../models/flight_model.dart';

/// Lower case, with the Arabic letters people type interchangeably unified
/// (أ/ا, ة/ه, ى/ي) and vowel marks removed.
String normalizeSearch(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'\s+'), ' ');

/// Partners list brands in English; customers may type them in Arabic.
const _arabicBrands = {
  'toyota': 'تويوتا',
  'hyundai': 'هيونداي',
  'kia': 'كيا',
  'nissan': 'نيسان',
  'mercedes': 'مرسيدس',
  'bmw': 'بي ام دبليو',
  'ford': 'فورد',
  'chevrolet': 'شيفروليه',
  'honda': 'هوندا',
  'mitsubishi': 'ميتسوبيشي',
  'mazda': 'مازدا',
  'renault': 'رينو',
  'peugeot': 'بيجو',
  'volkswagen': 'فولكس فاجن',
  'suzuki': 'سوزوكي',
  'lexus': 'لكزس',
  'jeep': 'جيب',
  'tesla': 'تسلا',
  'audi': 'اودي',
};

/// Whether every word of [query] is in the car's name, rental company or
/// pickup address.
bool carMatchesText(CarModel car, String query) {
  final words = normalizeSearch(query).split(' ');
  final brand = car.brand.toLowerCase();
  final arabicBrand = _arabicBrands.entries
      .where((entry) => brand.contains(entry.key))
      .map((entry) => entry.value)
      .join(' ');
  final text = normalizeSearch('${car.brand} ${car.model} $arabicBrand '
      '${car.partnerName ?? ''} ${car.pickupPlace}');
  return words.every(text.contains);
}

/// Libyan cities partners can list cars in whose English or Arabic name
/// contains [query]; names starting with it first.
List<String> carCitiesMatching(String query) {
  final wanted = normalizeSearch(query);
  if (wanted.length < 2) return const [];
  bool matches(String city, bool Function(String name) test) =>
      test(normalizeSearch(city)) ||
      test(normalizeSearch(AttractionModel.localizedCityName(city, 'ar')));
  final cities = {
    for (final airport in AirportOption.supported)
      if (airport.country.toLowerCase() == 'libya' ||
          airport.isoCountry == 'LY')
        airport.city,
  }.where((city) => matches(city, (name) => name.contains(wanted))).toList();
  int rank(String city) => matches(city, (name) => name == wanted)
      ? 0
      : matches(city, (name) => name.startsWith(wanted))
          ? 1
          : 2;
  cities.sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0 ? byRank : a.compareTo(b);
  });
  return cities.take(5).toList();
}
