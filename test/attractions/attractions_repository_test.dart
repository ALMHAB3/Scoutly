import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/attractions/data/attraction_search.dart';
import 'package:scoutly/features/attractions/data/attractions_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const places = AttractionsRepository();

  test('remembers the last search', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await places.lastSearch(language: 'ar'), isNull);

    places.remember(const AttractionSearch(
        city: ' Rabat ', country: 'ma', display: 'Rabat, Morocco'));
    await pumpEventQueue();

    final last = await places.lastSearch(language: 'ar');
    expect(last?.city, 'Rabat');
    expect(last?.country, 'ma');
    expect(last?.display, 'Rabat, Morocco');
    expect(last?.language, 'ar');
  });

  test('a search without a place replaces nothing', () async {
    SharedPreferences.setMockInitialValues({});
    places.remember(const AttractionSearch(city: 'Rabat'));
    places.remember(const AttractionSearch(query: 'arch'));
    await pumpEventQueue();

    expect((await places.lastSearch(language: 'en'))?.display, 'Rabat');
  });

  test('a destination stored from a trip by an earlier version is ignored',
      () async {
    SharedPreferences.setMockInitialValues({
      'attraction_last_city': 'Benghazi',
      'attraction_last_country': 'ly',
      'attraction_last_display': 'Benghazi',
    });

    expect(await places.lastSearch(language: 'en'), isNull);
  });
}
