import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/mvvm/list_view_model.dart';
import 'package:scoutly/core/mvvm/view_model.dart';
import 'package:scoutly/core/mvvm/view_model_builder.dart';
import 'package:scoutly/core/services/api_result.dart';

class _Numbers extends ListViewModel<int> {
  _Numbers(super.load);

  void change(int from, int to) => replace((item) => item == from, to);
}

class _Counter extends ViewModel {
  @override
  void follow(Listenable source) => super.follow(source);

  int value = 0;

  void add() {
    value++;
    notifyListeners();
  }
}

void main() {
  test('an answer that arrives after the screen closed is ignored', () {
    final counter = _Counter();
    expect(counter.isDisposed, isFalse);
    counter.dispose();
    counter.add();
    expect(counter.isDisposed, isTrue);
  });

  test('it passes on the changes of what it follows until it is closed', () {
    final source = ChangeNotifier();
    final counter = _Counter()..follow(source);
    var changes = 0;
    counter.addListener(() => changes++);
    source.notifyListeners();
    expect(changes, 1);
    counter.dispose();
    // ignore: invalid_use_of_protected_member
    expect(source.hasListeners, isFalse);
  });

  testWidgets('the builder follows its view model and closes it',
      (tester) async {
    final created = <_Counter>[];
    Widget screen() => ViewModelBuilder<_Counter>(
          create: () {
            created.add(_Counter());
            return created.last;
          },
          builder: (_, counter) =>
              Text('${counter.value}', textDirection: TextDirection.ltr),
        );
    await tester.pumpWidget(screen());
    expect(find.text('0'), findsOneWidget);
    created.single.add();
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    await tester.pumpWidget(screen());
    expect(created, hasLength(1), reason: 'a rebuild keeps the state');
    await tester.pumpWidget(const SizedBox());
    expect(created.single.isDisposed, isTrue);
  });

  group('a list', () {
    test('loads its items', () async {
      final answer = Completer<ApiResult<List<int>>>();
      final list = ListViewModel<int>(() => answer.future);
      final reload = list.reload();
      expect(list.isLoading, isTrue);
      answer.complete(ApiResult.success([1, 2]));
      await reload;
      expect(list.isLoading, isFalse);
      expect(list.items, [1, 2]);
      expect(list.error, isNull);
    });

    test('says when it is being read again', () async {
      var answer = Completer<ApiResult<List<int>>>();
      final list = ListViewModel<int>(() => answer.future);
      expect(list.isReading, isFalse);
      for (final result in [
        ApiResult.success([1]),
        ApiResult<List<int>>.failure('offline'),
      ]) {
        answer = Completer();
        final seen = <bool>[];
        void listener() => seen.add(list.isReading);
        list.addListener(listener);
        final reload = list.reload();
        answer.complete(result);
        await reload;
        expect(seen, [true, false]);
        list.removeListener(listener);
      }
      expect(list.items, [1]);
    });

    test('takes the newer copy of one item', () async {
      final numbers = _Numbers(() async => ApiResult.success([1, 2, 3]));
      numbers.change(2, 5);
      expect(numbers.items, isNull);
      await numbers.reload();
      numbers.change(2, 5);
      expect(numbers.items, [1, 5, 3]);
    });

    test('says why it could not load, and recovers', () async {
      var online = false;
      final list = ListViewModel<int>(() async =>
          online ? ApiResult.success([1]) : ApiResult.failure('No connection'));
      await list.reload();
      expect(list.isLoading, isFalse);
      expect(list.items, isNull);
      expect(list.error, 'No connection');
      online = true;
      await list.reload();
      expect(list.items, [1]);
      expect(list.error, isNull);
      online = false;
      await list.reload();
      expect(list.items, [1], reason: 'what was read before is kept');
      expect(list.error, 'No connection');
    });

    group('that is pulled', () {
      late ApiResult<List<int>> answer;
      late ListViewModel<int> list;
      setUp(() {
        answer = ApiResult.success([1]);
        list = ListViewModel<int>(() async => answer);
      });

      test('shows the newer items without a loader', () async {
        await list.reload();
        final loaders = <bool>[];
        list.addListener(() => loaders.add(list.isReading || list.isLoading));
        answer = ApiResult.success([1, 2]);
        expect(await list.refresh(), isTrue);
        expect(list.items, [1, 2]);
        expect(loaders, [false]);
      });

      test('keeps its items without an answer, and shows no error for them',
          () async {
        await list.reload();
        answer = ApiResult.failure('offline');
        expect(await list.refresh(), isFalse);
        expect(list.items, [1]);
        expect(list.error, isNull);
      });

      test('recovers from an error', () async {
        answer = ApiResult.failure('offline');
        await list.reload();
        expect(await list.refresh(), isFalse);
        expect(list.error, 'offline');
        answer = ApiResult.success([]);
        expect(await list.refresh(), isTrue);
        expect(list.error, isNull);
        expect(list.items, isEmpty);
      });
    });
  });
}
