import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/utils/json_values.dart';

void main() {
  test('numbers and yes/no values are read from text too', () {
    expect(intFromDynamic('12.9'), 12);
    expect(intFromDynamic(null, 3), 3);
    expect(intFromDynamic('x', 3), 3);
    expect(doubleFromDynamic('1.5'), 1.5);
    expect(doubleFromDynamic(true, 2), 2);
    expect(boolFromDynamic(' YES '), isTrue);
    expect(boolFromDynamic('0', true), isFalse);
    expect(boolFromDynamic(1), isTrue);
    expect(boolFromDynamic('maybe', true), isTrue);
    expect(stringFromDynamic(null, '-'), '-');
    expect(stringFromDynamic(7), '7');
  });
}
