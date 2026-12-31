import 'package:flutter/foundation.dart';

import '../services/api_result.dart';
import 'view_model.dart';

/// A list read from the server: loading, loaded or failed.
class ListViewModel<T> extends ViewModel {
  ListViewModel(this._load);

  final Future<ApiResult<List<T>>> Function() _load;

  /// Null until the first answer; kept when reading it again fails.
  List<T>? get items => _items;
  List<T>? _items;

  /// Why the last reading failed.
  String? get error => _error;
  String? _error;

  /// Nothing to show yet.
  bool get isLoading => _items == null && _error == null;

  /// An answer is on its way, also while older items are there.
  bool get isReading => _reading;
  bool _reading = false;

  /// Asks the server; override it when a list needs more than one answer.
  @protected
  Future<ApiResult<List<T>>> load() => _load();

  Future<void> reload() async {
    _reading = true;
    notifyListeners();
    final result = await load();
    _reading = false;
    _items = result.data ?? _items;
    _error = result.errorMessage;
    notifyListeners();
  }

  /// Reads the list again after a pull: what is shown stays until the answer,
  /// and also without one. False when there was none.
  Future<bool> refresh() async {
    final result = await load();
    _items = result.data ?? _items;
    if (result.isSuccess || _items == null) _error = result.errorMessage;
    notifyListeners();
    return result.isSuccess;
  }

  /// Takes over the server's newer copy of one item.
  @protected
  void replace(bool Function(T item) matches, T newer) {
    _items = _items
        ?.map((item) => matches(item) ? newer : item)
        .toList(growable: false);
    notifyListeners();
  }
}
