import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/onboarding/data/onboarding_repository.dart';
import 'package:scoutly/features/onboarding/view_models/onboarding_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Stored implements OnboardingRepository {
  _Stored(this.answer);

  final Future<void> Function() answer;
  int calls = 0;

  @override
  Future<bool> wasSeen() async => calls > 0;

  @override
  Future<void> markSeen() {
    calls++;
    return answer();
  }
}

void main() {
  test('the last page ends the introduction', () {
    final intro = OnboardingViewModel(onboarding: _Stored(() async {}));
    expect(intro.isLast, isFalse);
    var changes = 0;
    intro.addListener(() => changes++);
    intro.showPage(1);
    expect((intro.page, intro.isLast), (1, false));
    intro.showPage(2);
    expect((intro.page, intro.isLast), (2, true));
    expect(changes, 2);
  });

  test('it is remembered once, however often the button is pressed', () async {
    final stored = _Stored(() async {});
    final intro = OnboardingViewModel(onboarding: stored);
    final first = intro.finish();
    expect(intro.isFinishing, isTrue);
    expect(await intro.finish(), isFalse);
    expect(await first, isTrue);
    expect(stored.calls, 1);
  });

  testWidgets('a device that cannot remember it does not hold the customer up',
      (tester) async {
    for (final answer in <Future<void> Function()>[
      () => Future.error('no storage'),
      () => Completer<void>().future,
    ]) {
      bool? done;
      final intro = OnboardingViewModel(onboarding: _Stored(answer));
      unawaited(intro.finish().then((value) => done = value));
      await tester.pump(const Duration(seconds: 5));
      expect(done, isTrue);
    }
  });

  test('the device remembers that it was seen', () async {
    SharedPreferences.setMockInitialValues({});
    const repository = OnboardingRepository();
    expect(await repository.wasSeen(), isFalse);
    await repository.markSeen();
    expect(await repository.wasSeen(), isTrue);
  });
}
