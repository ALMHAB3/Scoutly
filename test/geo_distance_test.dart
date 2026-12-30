import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/utils/geo_distance.dart';

void main() {
  test('computes zero distance for identical valid coordinates', () {
    expect(
      distanceMeters(
        fromLatitude: 32.3754,
        fromLongitude: 15.0925,
        toLatitude: 32.3754,
        toLongitude: 15.0925,
      ),
      0,
    );
  });
}
