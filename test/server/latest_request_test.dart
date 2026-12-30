import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/latest_request.dart';

void main() {
  late LatestRequest requests;
  setUp(() => requests = LatestRequest());

  test('a new request gives up the one before it', () async {
    final first = Completer<String>();
    var stopped = false;
    final one = requests.run((stop) {
      stop.whenCancel.then((_) => stopped = true);
      return first.future;
    });
    expect(await requests.run((stop) async => 'second'), 'second');
    expect(stopped, isTrue);
    first.complete('first');
    expect(await one, 'first');
  });

  test('a request that has ended is not given up', () async {
    var stopped = false;
    await requests.run((stop) async {
      stop.whenCancel.then((_) => stopped = true);
    });
    requests.cancel();
    await Future<void>.delayed(Duration.zero);
    expect(stopped, isFalse);
  });

  test('the end of an old request does not forget the new one', () async {
    final old = Completer<void>(), latest = Completer<void>();
    final one = requests.run((_) => old.future);
    var stopped = false;
    final two = requests.run((stop) {
      stop.whenCancel.then((_) => stopped = true);
      return latest.future;
    });
    old.complete();
    await one;
    requests.cancel();
    latest.complete();
    await two;
    expect(stopped, isTrue);
  });
}
