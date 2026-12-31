import 'package:flutter_test/flutter_test.dart';

/// Pulls the page down as a customer does, from [from] or the middle of the
/// page, and waits for the answer.
Future<void> pullDown(WidgetTester tester, {Offset? from}) async {
  final page = tester.view.physicalSize / tester.view.devicePixelRatio;
  await tester.timedDragFrom(from ?? Offset(page.width / 2, page.height * .45),
      const Offset(0, 330), const Duration(milliseconds: 400));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}
