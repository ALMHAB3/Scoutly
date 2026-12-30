import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../services/api_result.dart';
import 'api_errors.dart';
import 'session_interceptor.dart';

/// The connection to the Scoutly server. Only repositories use it: each one
/// knows the addresses of its own feature.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const _configuredUrl = String.fromEnvironment('SCOUTLY_API_URL');

  static String get baseUrl {
    if (_configuredUrl.isNotEmpty) return _configuredUrl;

    // Android emulators need 10.0.2.2 to reach the host machine. Physical
    // devices should provide a LAN IP via --dart-define=SCOUTLY_API_URL or by
    // setting the environment before running the app.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080/api';
    }
    if (kIsWeb) return '/api';
    return 'http://127.0.0.1:8080/api';
  }

  /// A full link for an address on our server (`/api/...`); others unchanged.
  static String absoluteUrl(String url) => url.startsWith('/')
      ? Uri.base.resolve(baseUrl).resolve(url).toString()
      : url;

  /// Every request goes through it with the session of the customer. It
  /// throws when a request fails; [request] tells the reason instead.
  late final Dio http = _connect();

  static Dio _connect() {
    final http = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    ));
    http.interceptors.add(SessionInterceptor(http));
    return http;
  }

  /// Lets tests answer the requests without a server.
  @visibleForTesting
  set httpClientAdapterForTesting(HttpClientAdapter adapter) =>
      http.httpClientAdapter = adapter;

  /// What [send] returns, or why it failed in the customer's language.
  Future<ApiResult<T>> request<T>(Future<T> Function(Dio http) send) async {
    try {
      return ApiResult.success(await send(http));
    } catch (error, stack) {
      if (error is! DioException && error is! UserFacingException) {
        debugPrint('Unexpected API client error: $error\n$stack');
      }
      return ApiResult.failure(await requestErrorText(error));
    }
  }

  /// A request whose answer tells nothing but that it worked.
  Future<ApiResult<void>> send(Future<void> Function(Dio http) send) =>
      request<void>((http) async {
        await send(http);
      });

  /// The list under [key] in the answer of [path].
  Future<ApiResult<List<T>>> list<T>(
    String path,
    String key,
    T Function(Map<String, dynamic> row) read, {
    Map<String, dynamic>? query,
  }) =>
      request((http) async {
        final answer = await http.get(path, queryParameters: query);
        return rowsOf(answer.data, key).map(read).toList();
      });

  /// Adds an entry to the ones at [path], or replaces the one with [id].
  Future<ApiResult<void>> save(String path, Map<String, dynamic> entry,
          {String? id}) =>
      send((http) => id == null || id.isEmpty
          ? http.post(path, data: entry)
          : http.put('$path/$id', data: entry));
}

/// The rows of the list under [key] in an answer of the server.
List<Map<String, dynamic>> rowsOf(Object? answer, String key) {
  final rows = answer is Map ? answer[key] : null;
  if (rows is! List) throw FormatException('The answer must contain $key');
  return [
    for (final row in rows)
      if (row is Map) Map<String, dynamic>.from(row),
  ];
}

/// What an answer of a search names as missing in its results.
List<String> warningsOf(Object? answer) {
  final warnings = answer is Map ? answer['warnings'] : null;
  return List.unmodifiable([
    if (warnings is List)
      for (final warning in warnings)
        if ('$warning'.trim() case final text when text.isNotEmpty) text,
  ]);
}
