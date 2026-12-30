import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/view_models/airport_search_view_model.dart';
import 'package:scoutly/models/flight_model.dart';

import 'fakes.dart';

void main() {
  late FakeFlightsRepository flights;
  late AirportSearchViewModel search;
  setUp(() {
    flights = FakeFlightsRepository();
    search = AirportSearchViewModel(flights: flights);
  });

  List<String> codes() => [for (final airport in search.airports) airport.code];

  test('starts with the known airports until the server answers', () async {
    expect(codes(), contains('MJI'));
    expect(search.isLoading, isTrue);
    await search.load();
    expect(flights.calls, ['airports ']);
    expect(codes(), ['TUN']);
    expect(search.isLoading, isFalse);
  });

  testWidgets('asks when the typing pauses', (tester) async {
    await search.load();
    search.type('tu');
    expect(search.airports, isEmpty);
    expect(search.isLoading, isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    search.type(' tun ');
    await tester.pump(const Duration(milliseconds: 340));
    expect(flights.calls, ['airports ']);
    await tester.pump(const Duration(milliseconds: 20));
    expect(flights.calls, ['airports ', 'airports tun']);
    expect(search.query, ' tun ');
    expect(codes(), ['TUN']);
  });

  testWidgets('an older answer does not replace what was typed since',
      (tester) async {
    final first = Completer<List<AirportOption>>();
    flights.onAirports = (query) =>
        query.isEmpty ? first.future : Future.value([airport('GHT', 'Ghat')]);
    unawaited(search.load());
    search.type('gh');
    await tester.pump(const Duration(milliseconds: 400));
    first.complete([airport('TUN', 'Tunis')]);
    await tester.pump();
    expect(codes(), ['GHT']);
  });

  test('a failing search finds nothing', () async {
    flights.onAirports = (_) async => throw StateError('offline');
    await search.load();
    expect(search.airports, isEmpty);
    expect(search.isLoading, isFalse);
  });

  testWidgets('a closed search asks nothing more', (tester) async {
    search
      ..type('tun')
      ..dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(flights.calls, isEmpty);
  });
}
