import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/models/libyan_cities.dart';

void main() {
  List<String> matches(String typed) =>
      [for (final city in libyanCitiesMatching(typed)) city.name];

  test('a city is found from its first letter', () {
    expect(matches('ط'), ['Tripoli', 'Tobruk']);
    expect(matches('س'), ['Susa', 'Sirte', 'Sebha']);
    expect(matches('طر').first, 'Tripoli');
    expect(matches('مص').first, 'Misrata');
    expect(matches('T').first, 'Tripoli');
    expect(matches('BEN').first, 'Benghazi');
  });

  test('letters typed for one another and other spellings are found', () {
    expect(matches('اجد'), ['Ajdabiya']);
    expect(matches('مصراته').first, 'Misrata');
    expect(matches('sabh').first, 'Sebha');
    for (final typed in ['الخ', 'خم', 'الخمس', 'Al Kh', 'kho']) {
      expect(matches(typed).first, 'Khoms', reason: typed);
    }
  });

  test('letters inside a name come last, and only two of them or more', () {
    expect(matches('رابلس'), ['Tripoli']);
    expect(matches('ب'), isNot(contains('Tripoli')));
  });

  test('another place is none of them', () {
    for (final typed in ['', ' ', 'دبي', 'London']) {
      expect(matches(typed), isEmpty, reason: typed);
    }
  });

  test('a whole name in any spelling is that city', () {
    for (final name in ['Zawiya', ' az zawiyah ', 'الزاوية', 'الزاويه']) {
      expect(libyanCityNamed(name)?.name, 'Zawiya', reason: name);
    }
    for (final other in ['', 'ا', 'Zaw', 'الزا', 'Tunis']) {
      expect(libyanCityNamed(other), isNull, reason: other);
    }
  });

  test('a place belongs to the closest city', () {
    expect(libyanCityNear(32.75, 12.72)?.name, 'Zawiya');
    expect(libyanCityNear(32.89, 13.28)?.name, 'Tripoli');
    expect(libyanCityNear(0, 0), isNull);
    expect(libyanCityNear(91, 13), isNull);
  });

  test('the server knows the same cities', () {
    final server =
        File('backend/src/main/java/com/scoutly/api/LibyanPlaces.java')
            .readAsStringSync();
    final cities = server.substring(server.indexOf('CITIES = List.of('),
        server.indexOf('LANDMARKS = List.of('));
    String names(Iterable<String?> names) => names.join(', ');
    expect(
      [
        for (final city in libyanCities)
          names([
            city.name,
            city.nameAr,
            '${city.latitude}',
            '${city.longitude}',
            ...city.spellings,
          ]),
      ],
      [
        for (final city in RegExp(
                r'city\("([^"]+)", "([^"]+)", ([\d.]+), ([\d.]+)((?:,\s*"[^"]+")*)\)')
            .allMatches(cities))
          names([
            city[1],
            city[2],
            '${double.parse(city[3]!)}',
            '${double.parse(city[4]!)}',
            for (final name in RegExp('"([^"]+)"').allMatches(city[5]!))
              name[1],
          ]),
      ],
    );
  });
}
