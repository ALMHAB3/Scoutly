import 'package:dio/dio.dart';

/// Requests of one kind of which only the newest matters: the one before it
/// is given up.
class LatestRequest {
  CancelToken? _open;

  Future<T> run<T>(Future<T> Function(CancelToken stop) send) async {
    cancel();
    final stop = _open = CancelToken();
    try {
      return await send(stop);
    } finally {
      if (identical(_open, stop)) _open = null;
    }
  }

  void cancel() {
    _open?.cancel('Not needed any more');
    _open = null;
  }
}
