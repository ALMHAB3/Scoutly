import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accepts one access token and trades one refresh token.
class _Server implements HttpClientAdapter {
  String validAccess = 'access-2';
  int refreshStatus = 200;
  int refreshCalls = 0;
  bool offline = false;
  final requests = <RequestOptions>[];
  final bodies = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (offline) {
      throw DioException.connectionError(
          requestOptions: options, reason: 'offline');
    }
    requests.add(options);
    final bytes = <int>[];
    if (requestStream != null) await requestStream.forEach(bytes.addAll);
    bodies.add(utf8.decode(bytes, allowMalformed: true));
    if (options.path == '/auth/refresh') {
      refreshCalls++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return _json(refreshStatus, {
        'token': 'access-2',
        'refresh_token': 'refresh-2',
        'expires_in': 3600,
      });
    }
    if (options.path == '/auth/login') {
      return _json(200, {
        'token': 'access-1',
        'refresh_token': 'refresh-1',
        'expires_in': 3600,
        'user': {'id': 1, 'name': 'Ali', 'email': 'ali@example.com'},
      });
    }
    if (options.headers['Authorization'] != 'Bearer $validAccess') {
      return _json(401, {'message': 'Unauthorized'});
    }
    return _json(200, {
      'favorites': <Object>[],
      'user': {'id': 1, 'name': 'Ali', 'email': 'ali@example.com'},
    });
  }

  ResponseBody _json(int status, Object body) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = ApiService.instance;
  const storage = FlutterSecureStorage();
  late _Server server;
  late int expired;

  void signedIn({Duration expiresIn = const Duration(hours: 1)}) =>
      FlutterSecureStorage.setMockInitialValues({
        'auth_token': 'access-1',
        'auth_refresh_token': 'refresh-1',
        'auth_token_expires_at':
            DateTime.now().add(expiresIn).toUtc().toIso8601String(),
      });

  setUp(() {
    api.currentUser = null;
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    api.httpClientAdapterForTesting = server;
    expired = 0;
    api.onSessionExpired = () => expired++;
  });

  test('sign-in announces refresh support and stores both tokens', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final result = await api.login(email: 'ali@example.com', password: 'x');
    expect(result.isSuccess, isTrue);
    expect(server.requests.single.headers['X-Session-Refresh'], '1');
    expect(await storage.read(key: 'auth_token'), 'access-1');
    expect(await storage.read(key: 'auth_refresh_token'), 'refresh-1');
  });

  test('requests that expire together share one renewal', () async {
    signedIn();
    final results = await Future.wait(
        [api.getFavorites(), api.getFavorites(), api.getFavorites()]);
    expect(results.every((r) => r.isSuccess), isTrue);
    expect(server.refreshCalls, 1);
    expect(await storage.read(key: 'auth_token'), 'access-2');
    expect(await storage.read(key: 'auth_refresh_token'), 'refresh-2');
    expect(expired, 0);
  });

  test('renews before the token expires', () async {
    signedIn(expiresIn: const Duration(seconds: 30));
    expect((await api.getFavorites()).isSuccess, isTrue);
    expect(server.requests.map((r) => r.path), ['/auth/refresh', '/favorites']);
  });

  test('a photo upload is sent again after a renewal', () async {
    signedIn();
    final result = await api.updateProfile(
      name: 'Ali',
      phone: '0912345678',
      photo: XFile.fromData(Uint8List.fromList(utf8.encode('photo-bytes')),
          name: 'me.png', mimeType: 'image/png', path: 'me.png'),
    );
    expect(result.isSuccess, isTrue, reason: result.errorMessage);
    expect(server.bodies.first, contains('photo-bytes'));
    expect(server.bodies.last, contains('photo-bytes'));
    final type = server.requests.last.headers[Headers.contentTypeHeader];
    final boundary = type.toString().split('boundary=').last;
    expect(server.bodies.last, contains(boundary));
  });

  test('a refused renewal signs the user out', () async {
    signedIn();
    server.refreshStatus = 401;
    expect((await api.getFavorites()).isSuccess, isFalse);
    expect(expired, 1);
    expect(await storage.read(key: 'auth_token'), isNull);
    expect(await storage.read(key: 'auth_refresh_token'), isNull);
  });

  test('a server fault or no network keeps the session', () async {
    signedIn();
    server.refreshStatus = 503;
    expect((await api.getFavorites()).isSuccess, isFalse);
    server.offline = true;
    expect(await api.restoreSession(), isFalse);
    expect(expired, 0);
    expect(await storage.read(key: 'auth_refresh_token'), 'refresh-1');
  });

  test('a session without a refresh token ends at 401 as before', () async {
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'access-1'});
    expect((await api.getFavorites()).isSuccess, isFalse);
    expect(server.refreshCalls, 0);
    expect(expired, 1);
  });

  test('sign-out removes the refresh token', () async {
    signedIn();
    await api.logout();
    expect(await storage.read(key: 'auth_token'), isNull);
    expect(await storage.read(key: 'auth_refresh_token'), isNull);
  });

  test('requests refused together end the session once and forget the user',
      () async {
    signedIn();
    server.refreshStatus = 401;
    api.currentUser = const UserModel(
        id: 1, name: 'Ali', email: 'ali@example.com', phone: '', role: 'admin');
    await Future.wait(
        [api.getFavorites(), api.getFavorites(), api.getFavorites()]);
    expect(expired, 1);
    expect(api.currentUser, isNull);
  });

  test('opening the app offline keeps the signed-in account', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await api.login(email: 'ali@example.com', password: 'x');
    api.currentUser = null;
    server.offline = true;
    expect(await api.restoreSession(), isTrue);
    expect(api.currentUser?.email, 'ali@example.com');
    expect(expired, 0);
  });

  test('nearby hotels never include sample hotels', () async {
    signedIn();
    server.offline = true;
    await expectLater(
        api.nearbyHotels(lat: 32.89, lng: 13.19), throwsA(isA<DioException>()));
  });
}
