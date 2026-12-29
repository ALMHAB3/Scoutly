import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/mvvm/list_view_model.dart';
import 'package:scoutly/core/mvvm/view_model.dart';
import 'package:scoutly/core/mvvm/view_model_builder.dart';
import 'package:scoutly/core/services/api_result.dart';

class _Counter extends ViewModel {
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
  });
}
