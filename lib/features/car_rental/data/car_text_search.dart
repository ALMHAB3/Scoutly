import '../../../core/utils/search_text.dart';
import '../../../models/car_model.dart';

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
