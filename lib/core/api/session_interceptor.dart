import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../services/secure_token_store.dart';
import 'session.dart';

/// Sends every request with the session, renews the session when it expires,
/// and ends it when the server does not accept it any more.
class SessionInterceptor extends Interceptor {
  SessionInterceptor(this._http);

  final Dio _http;

  static const _refreshPath = '/auth/refresh';
  static const _retriedKey = 'retriedAfterRefresh';

  static Session get _session => Session.instance;
  static SecureTokenStore get _tokens => Session.instance.tokens;

  bool _ended = false;

  /// The one renewal in flight. A refresh token works once, so requests that
  /// expire together must share it.
  Future<_Renewal>? _renewing;

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.path == _refreshPath) return handler.next(options);
    final token = await _currentToken();
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
      _ended = false;
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final sent = err.requestOptions.headers['Authorization'];
    if (err.response?.statusCode != 401 || sent == null) {
      return handler.next(err);
    }
    if (err.requestOptions.extra[_retriedKey] != true) {
      final renewal = await _renewAfter401(sent.toString());
      if (renewal == _Renewal.renewed) {
        try {
          return handler.resolve(await _retry(err.requestOptions));
        } on DioException catch (retryError) {
          return handler.next(retryError);
        }
      }
      // No answer about the session: keep it for the next attempt.
      if (renewal == _Renewal.unreachable) return handler.next(err);
    }
    // Requests that fail together end the session once.
    final alreadyEnded = _ended;
    _ended = true;
    await _session.end();
    if (!alreadyEnded) _session.onExpired?.call();
    handler.next(err);
  }

  /// The access token, renewed first when it is about to expire. Public
  /// endpoints answer an expired token as a guest instead of with 401, so
  /// waiting for a 401 is not enough.
  Future<String?> _currentToken() async {
    final expiry = await _tokens.readExpiry();
    if (expiry != null &&
        DateTime.now().isAfter(expiry.subtract(const Duration(minutes: 1)))) {
      await _renew();
    }
    return _tokens.read();
  }

  Future<_Renewal> _renewAfter401(String sentAuthorization) async {
    final current = await _tokens.read();
    // Another request has renewed the session in the meantime.
    if (current != null && 'Bearer $current' != sentAuthorization) {
      return _Renewal.renewed;
    }
    return _renew();
  }

  Future<_Renewal> _renew() =>
      _renewing ??= _requestRenewal().whenComplete(() => _renewing = null);

  Future<_Renewal> _requestRenewal() async {
    final refreshToken = await _tokens.readRefreshToken();
    if (refreshToken == null) return _Renewal.rejected;
    try {
      final answer =
          await _http.post(_refreshPath, data: {'refresh_token': refreshToken});
      // Signed out, or in as someone else, while waiting: drop the answer.
      if (await _tokens.readRefreshToken() != refreshToken) {
        return _Renewal.rejected;
      }
      await _session.saveTokens(answer.data as Map<String, dynamic>);
      return _Renewal.renewed;
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) return _Renewal.unreachable;
      if (await _tokens.readRefreshToken() == refreshToken) {
        await _tokens.forgetRefreshToken();
      }
      return _Renewal.rejected;
    } catch (error) {
      debugPrint('Session renewal failed: $error');
      return _Renewal.unreachable;
    }
  }

  Future<Response<dynamic>> _retry(RequestOptions options) {
    options.extra[_retriedKey] = true;
    final data = options.data;
    // A form can be sent only once.
    if (data is FormData) options.data = data.clone();
    return _http.fetch(options);
  }
}

/// What came of trying to renew the session.
enum _Renewal { renewed, rejected, unreachable }
