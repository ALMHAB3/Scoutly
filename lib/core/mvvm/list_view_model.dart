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

  bool get isLoading => _items == null && _error == null;

  Future<void> reload() async {
    final result = await _load();
    _items = result.data ?? _items;
    _error = result.errorMessage;
    notifyListeners();
  }
}
