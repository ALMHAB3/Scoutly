import 'package:flutter/foundation.dart';

/// The state and decisions of one screen, without widgets (docs/MVVM.md).
///
/// Answers often arrive after the customer left the screen, so telling the
/// listeners of a closed view model does nothing instead of failing.
abstract class ViewModel extends ChangeNotifier {
  bool _disposed = false;
  bool get isDisposed => _disposed;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
