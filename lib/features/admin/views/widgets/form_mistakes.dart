import 'package:flutter/widgets.dart';

/// Shows the mistakes of a long form and scrolls to the first one; true when
/// there are none. Every field has to be built, so put them in a
/// [SingleChildScrollView] instead of a [ListView].
bool showMistakes(GlobalKey<FormState> form) {
  final wrong = form.currentState!.validateGranularly();
  if (wrong.isEmpty) return true;
  final first = wrong.first.context;
  for (final edge in [
    ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    ScrollPositionAlignmentPolicy.keepVisibleAtStart,
  ]) {
    Scrollable.ensureVisible(first, alignmentPolicy: edge);
  }
  return false;
}
