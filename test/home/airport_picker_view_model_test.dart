import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/home/view_models/airport_picker_view_model.dart';
import 'package:scoutly/models/flight_model.dart';

import 'fakes.dart';

void main() {
  final known = [airport('MJI', 'Tripoli'), airport('MRA', 'Misrata')];
  final tunis = airport('TUN', 'Tunis');
  final sfax = airport('SFA', 'Sfax');
  late FakeHomeRepository home;
  late AirportPickerViewModel picker;
  setUp(() {
    home = FakeHomeRepository()..search = (_) async => found([tunis]);
    picker = AirportPickerViewModel(known, home: home);
  });

  List<String> codes() => [for (final airport in picker.results) airport.code];

  test('it starts with the airports it was given', () {
    expect(codes(), ['MJI', 'MRA']);
    expect(picker.isLoading, isFalse);
  });

  testWidgets('typing filters at once and asks the server after a pause',
      (tester) async {
    picker.type('mis');
    expect(codes(), ['MRA']);
    expect(picker.isLoading, isTrue);
    await tester.pump(const Duration(milliseconds: 300));
    picker.type('tun');
    expect(codes(), isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    expect(home.calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 60));
    expect(home.calls, ['airports "tun"']);
    expect(codes(), ['TUN']);
    expect(picker.isLoading, isFalse);
  });

  testWidgets('one letter stays on the phone', (tester) async {
    picker.type('t');
    expect(picker.isLoading, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(home.calls, isEmpty);
    expect(await picker.submit(' t '), isNull);
    expect(home.calls, isEmpty);
  });

  testWidgets('an answer to older letters is ignored', (tester) async {
    final slow = Completer<AirportSearchResult>();
    home.search =
        (query) => query == 'sf' ? slow.future : Future.value(found([tunis]));
    picker.type('sf');
    await tester.pump(const Duration(milliseconds: 400));
    picker.type('tun');
    await tester.pump(const Duration(milliseconds: 400));
    slow.complete(found([sfax]));
    await tester.pump();
    expect(codes(), ['TUN']);
  });

  testWidgets('without the server the known airports are filtered',
      (tester) async {
    home.search = (_) async => throw Exception('offline');
    picker.type('misrata');
    await tester.pump(const Duration(milliseconds: 400));
    expect(codes(), ['MRA']);
    expect(picker.isLoading, isFalse);
  });

  group('the search key', () {
    test('takes the only airport with this code or name', () async {
      for (final type in ['airport_code', 'airport_name']) {
        home.search = (_) async => found([tunis], type: type);
        expect((await picker.submit('TUN'))?.code, 'TUN');
      }
    });

    test('lists the airports otherwise', () async {
      expect(await picker.submit('tunisia'), isNull);
      expect(codes(), ['TUN']);
      home.search = (_) async => found([tunis, sfax], type: 'airport_name');
      expect(await picker.submit('airport'), isNull);
      expect(codes(), ['TUN', 'SFA']);
      expect(picker.isLoading, isFalse);
    });

    testWidgets('does not wait for the pause', (tester) async {
      picker.type('tun');
      await picker.submit('tun');
      await tester.pump(const Duration(seconds: 1));
      expect(home.calls, ['airports "tun"']);
    });

    test('keeps the list when the server is away', () async {
      home.search = (_) async => throw Exception('offline');
      expect(await picker.submit('TUN'), isNull);
      expect(codes(), ['MJI', 'MRA']);
      expect(picker.isLoading, isFalse);
    });

    test('chooses nothing after the list was closed', () async {
      home.search = (_) async => found([tunis], type: 'airport_code');
      final choice = picker.submit('TUN');
      picker.dispose();
      expect(await choice, isNull);
    });
  });

  testWidgets('a closed list asks nothing more', (tester) async {
    picker
      ..type('tun')
      ..dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(home.calls, isEmpty);
  });
}
