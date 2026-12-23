import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/models/attraction_model.dart';

void main() {
  test('attraction JSON reads place and country visit totals', () {
    final place = AttractionModel.fromJson({
      'id': 'featured',
      'name': 'Featured place',
      'city': 'Tripoli',
      'country': 'Libya',
      'category': 'landmark',
      'rating': 4.5,
      'review_count': 20,
      'visit_count': 41,
      'country_visit_count': 72,
      'source_provider': 'geoapify',
      'source_attribution': 'Geoapify · OpenStreetMap contributors',
      'wikidata_id': 'Q123',
      'description': '',
      'latitude': 0,
      'longitude': 0,
      'tags': <String>[],
    });

    expect(place.visitCount, 41);
    expect(place.countryVisitCount, 72);
    expect(place.isExternal, isTrue);
    expect(place.wikidataId, 'Q123');
  });

  test('photo credit and the Arabic description are read and kept', () {
    final json = {
      'id': 'guide-ghirza',
      'name': 'Ghirza',
      'description': 'Romano-Libyan settlement',
      'description_ar': 'مستوطنة ليبية رومانية',
      'category': 'historical',
      'image_credit': 'Jona Lendering · CC BY-SA 2.0',
      'image_license_url': 'https://creativecommons.org/licenses/by-sa/2.0/',
      'image_source_url': 'https://commons.wikimedia.org/wiki/File:G.jpg',
      'latitude': null,
      'longitude': null,
    };
    final place = AttractionModel.fromJson(json);

    expect(place.displayDescription('ar'), 'مستوطنة ليبية رومانية');
    expect(place.displayDescription('en'), 'Romano-Libyan settlement');
    final copy = place.toJson();
    for (final key in [
      'image_credit',
      'image_license_url',
      'image_source_url'
    ]) {
      expect(copy[key], json[key]);
    }
  });
}
