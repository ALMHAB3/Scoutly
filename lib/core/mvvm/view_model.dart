import 'package:flutter/foundation.dart';

/// The state and decisions of one screen, without widgets (docs/MVVM.md).
///
/// Answers often arrive after the customer left the screen, so telling the
/// listeners of a closed view model does nothing instead of failing.
abstract class ViewModel extends ChangeNotifier {
  final _followed = <Listenable>[];
  bool _disposed = false;
  bool get isDisposed => _disposed;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  /// Passes on the changes of something that outlives the screen, such as the
  /// saved places, until the view model is closed.
  @protected
  void follow(Listenable source) {
    source.addListener(notifyListeners);
    _followed.add(source);
  }

  @override
  void dispose() {
    _disposed = true;
    for (final source in _followed) {
      source.removeListener(notifyListeners);
    }
    super.dispose();
  }
}
