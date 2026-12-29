import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/home/data/home_repository.dart';

import 'locations.dart';

void main() {
  test('the nearest airport follows the location of the phone', () async {
    const home = HomeRepository(location: InTripoli());
    expect((await home.nearestAirport())?.code, 'MJI');
  });

  test('without the location there is none, and no error', () async {
    const home = HomeRepository(location: NoLocation());
    expect(await home.nearestAirport(), isNull);
  });

  test('a picture of the server gets its address, others stay', () {
    const home = HomeRepository();
    expect(home.pictureUrl('https://cdn.example.com/a.jpg'),
        'https://cdn.example.com/a.jpg');
    expect(home.pictureUrl('/api/media/1'), endsWith('/api/media/1'));
    expect(home.pictureUrl('/api/media/1'), isNot('/api/media/1'));
  });
}
