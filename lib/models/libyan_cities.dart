import '../core/utils/geo_distance.dart';
import '../core/utils/search_text.dart';

/// A city of Libya, with the other spellings of its name.
typedef LibyanCity = ({
  String name,
  String nameAr,
  double latitude,
  double longitude,
  List<String> spellings,
});

LibyanCity _city(
        String name, String nameAr, double latitude, double longitude,
        [List<String> spellings = const []]) =>
    (
      name: name,
      nameAr: nameAr,
      latitude: latitude,
      longitude: longitude,
      spellings: spellings,
    );

/// The cities the server knows (`LibyanPlaces.java`), the best known first.
final List<LibyanCity> libyanCities = List.unmodifiable([
  _city('Tripoli', 'طرابلس', 32.8872, 13.1913, ['Tarabulus']),
  _city('Benghazi', 'بنغازي', 32.1167, 20.0686, ['Bengasi', 'بني غازي']),
  _city('Misrata', 'مصراتة', 32.3754, 15.0925, ['Misurata', 'مصراته']),
  _city('Khoms', 'الخمس', 32.6486, 14.2619, ['Al Khums']),
  _city('Sabratha', 'صبراتة', 32.7934, 12.4885, ['Sabrata']),
  _city('Shahhat', 'شحات', 32.8281, 21.8622, ['Shahat']),
  _city('Susa', 'سوسة', 32.8990, 21.9720, ['Sousa']),
  _city('Al Bayda', 'البيضاء', 32.7627, 21.7551, ['Bayda', 'Beida']),
  _city('Derna', 'درنة', 32.7670, 22.6367, ['Darnah']),
  _city('Tobruk', 'طبرق', 32.0836, 23.9764, ['Tubruq']),
  _city('Al Marj', 'المرج', 32.4925, 20.8300, ['Marj', 'Barce']),
  _city('Ajdabiya', 'أجدابيا', 30.7554, 20.2263, ['Ajdabia', 'اجدابية']),
  _city('Sirte', 'سرت', 31.2089, 16.5887, ['Surt']),
  _city('Zliten', 'زليتن', 32.4674, 14.5687, ['Zlitan']),
  _city('Bani Walid', 'بني وليد', 31.7566, 13.9942),
  _city('Tarhuna', 'ترهونة', 32.4350, 13.6332, ['Tarhona']),
  _city('Gharyan', 'غريان', 32.1722, 13.0203, ['Garian']),
  _city('Yafran', 'يفرن', 32.0633, 12.5286, ['Yefren']),
  _city('Nalut', 'نالوت', 31.8685, 10.9812),
  _city('Zintan', 'الزنتان', 31.9315, 12.2529),
  _city('Zawiya', 'الزاوية', 32.7571, 12.7276, ['Az Zawiyah', 'Zawia']),
  _city('Zuwara', 'زوارة', 32.9312, 12.0820, ['Zuara', 'Zwara']),
  _city('Ghadames', 'غدامس', 30.1337, 9.5007, ['Ghadamis']),
  _city('Sebha', 'سبها', 27.0377, 14.4283, ['Sabha']),
  _city('Ubari', 'أوباري', 26.5921, 12.7805, ['Awbari']),
  _city('Murzuq', 'مرزق', 25.9155, 13.9184, ['Murzuk']),
  _city('Germa', 'جرمة', 26.5440, 13.0670, ['Garma']),
  _city('Ghat', 'غات', 24.9640, 10.1728),
  _city('Hun', 'هون', 29.1268, 15.9477, ['Houn', 'Jufra', 'الجفرة']),
  _city('Awjila', 'أوجلة', 29.1081, 21.2869, ['Awjilah', 'Augila']),
  _city('Kufra', 'الكفرة', 24.1789, 23.3103, ['Al Kufrah']),
]);

/// The city with this whole name, in any of its spellings.
LibyanCity? libyanCityNamed(String name) {
  final text = normalizeSearch(name);
  return libyanCities
      .where((city) => [city.name, city.nameAr, ...city.spellings]
          .any((spelling) => normalizeSearch(spelling) == text))
      .firstOrNull;
}

/// The city closest to a place, or null when that is no place.
LibyanCity? libyanCityNear(double latitude, double longitude) {
  if (!validCoordinates(latitude, longitude)) return null;
  double distance(LibyanCity city) => distanceMeters(
        fromLatitude: latitude,
        fromLongitude: longitude,
        toLatitude: city.latitude,
        toLongitude: city.longitude,
      )!;
  return libyanCities.reduce((a, b) => distance(b) < distance(a) ? b : a);
}

/// The cities of an incomplete name such as "طر" or "khom", closest first.
/// The article may be left out, and two letters may also be inside a name.
List<LibyanCity> libyanCitiesMatching(String typed) {
  final text = normalizeSearch(typed);
  if (text.isEmpty) return const [];
  const none = 4;
  int distance(LibyanCity city) {
    var best = none;
    for (final spelling in [city.name, city.nameAr, ...city.spellings]) {
      final name = normalizeSearch(spelling);
      for (final form in [name, name.replaceFirst(RegExp('^(ال|al )'), '')]) {
        final distance = form == text
            ? 0
            : form.startsWith(text)
                ? 1
                : form.contains(' $text')
                    ? 2
                    : text.length > 1 && form.contains(text)
                        ? 3
                        : none;
        if (distance < best) best = distance;
      }
    }
    return best;
  }

  return [
    for (var wanted = 0; wanted < none; wanted++)
      ...libyanCities.where((city) => distance(city) == wanted),
  ];
}
