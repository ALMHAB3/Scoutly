import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/auth/data/auth_repository.dart';
import 'package:scoutly/features/hotel_booking/data/hotels_repository.dart';
import 'package:scoutly/features/profile/data/profile_repository.dart';
import 'package:scoutly/features/splash/data/startup_repository.dart';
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
  final session = Session.instance;
  const auth = AuthRepository();
  const startup = StartupRepository();
  const storage = FlutterSecureStorage();
  late _Server server;
  late int expired;

  Future<ApiResult<void>> favorites() =>
      ApiClient.instance.send((http) => http.get('/favorites'));

  void signedIn({Duration expiresIn = const Duration(hours: 1)}) =>
      FlutterSecureStorage.setMockInitialValues({
        'auth_token': 'access-1',
        'auth_refresh_token': 'refresh-1',
        'auth_token_expires_at':
            DateTime.now().add(expiresIn).toUtc().toIso8601String(),
      });

  setUp(() {
    session.user = null;
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    ApiClient.instance.httpClientAdapterForTesting = server;
    expired = 0;
    session.onExpired = () => expired++;
  });

  test('sign-in announces refresh support and stores both tokens', () async {
    FlutterSecureStorage.setMockInitialValues({});
    server.validAccess = 'access-1';
    final result = await auth.signIn(email: 'ali@example.com', password: 'x');
    expect(result.isSuccess, isTrue);
    expect(server.requests.first.headers['X-Session-Refresh'], '1');
    expect(await storage.read(key: 'auth_token'), 'access-1');
    expect(await storage.read(key: 'auth_refresh_token'), 'refresh-1');
  });

  test('requests that expire together share one renewal', () async {
    signedIn();
    final results = await Future.wait([favorites(), favorites(), favorites()]);
    expect(results.every((r) => r.isSuccess), isTrue);
    expect(server.refreshCalls, 1);
    expect(await storage.read(key: 'auth_token'), 'access-2');
    expect(await storage.read(key: 'auth_refresh_token'), 'refresh-2');
    expect(expired, 0);
  });

  test('renews before the token expires', () async {
    signedIn(expiresIn: const Duration(seconds: 30));
    expect((await favorites()).isSuccess, isTrue);
    expect(server.requests.map((r) => r.path), ['/auth/refresh', '/favorites']);
  });

  test('a photo upload is sent again after a renewal', () async {
    signedIn();
    final result = await const ProfileRepository().update(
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
    expect((await favorites()).isSuccess, isFalse);
    expect(expired, 1);
    expect(await storage.read(key: 'auth_token'), isNull);
    expect(await storage.read(key: 'auth_refresh_token'), isNull);
  });

  test('a server fault or no network keeps the session', () async {
    signedIn();
    server.refreshStatus = 503;
    expect((await favorites()).isSuccess, isFalse);
    server.offline = true;
    expect(await startup.restoreSession(), isFalse);
    expect(expired, 0);
    expect(await storage.read(key: 'auth_refresh_token'), 'refresh-1');
  });

  test('a session without a refresh token ends at 401 as before', () async {
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'access-1'});
    expect((await favorites()).isSuccess, isFalse);
    expect(server.refreshCalls, 0);
    expect(expired, 1);
  });

  test('sign-out removes the refresh token', () async {
    signedIn();
    await auth.signOut();
    expect(await storage.read(key: 'auth_token'), isNull);
    expect(await storage.read(key: 'auth_refresh_token'), isNull);
  });

  test('requests refused together end the session once and forget the user',
      () async {
    signedIn();
    server.refreshStatus = 401;
    session.user = const UserModel(
        id: 1, name: 'Ali', email: 'ali@example.com', phone: '', role: 'admin');
    await Future.wait([favorites(), favorites(), favorites()]);
    expect(expired, 1);
    expect(session.user, isNull);
  });

  test('opening the app offline keeps the signed-in account', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await auth.signIn(email: 'ali@example.com', password: 'x');
    session.user = null;
    server.offline = true;
    expect(await startup.restoreSession(), isTrue);
    expect(session.user?.email, 'ali@example.com');
    expect(expired, 0);
  });

  test('nearby hotels never include sample hotels', () async {
    signedIn();
    server.offline = true;
    await expectLater(const HotelsRepository().near(32.89, 13.19),
        throwsA(isA<DioException>()));
  });

  group('reading the account again', () {
    const old =
        UserModel(id: 1, name: 'Old name', email: 'ali@example.com', phone: '');
    setUp(() {
      signedIn();
      server.validAccess = 'access-1';
    });

    test('takes over what the server knows', () async {
      session.user = old;
      expect((await const ProfileRepository().readAccount()).isSuccess, isTrue);
      expect(session.user?.name, 'Ali');
      session.user = null;
      expect(await session.restoreSavedUser(), isTrue);
      expect(session.user?.name, 'Ali', reason: 'also kept on the device');
    });

    test('keeps the account without an answer', () async {
      session.user = old;
      server.offline = true;
      expect((await const ProfileRepository().readAccount()).isFailure, isTrue);
      expect(session.user, old);
    });

    test('asks nothing for a guest', () async {
      expect((await const ProfileRepository().readAccount()).isSuccess, isTrue);
      expect(server.requests, isEmpty);
    });

    test('does not sign in who signed out meanwhile', () async {
      session.user = old;
      final reading = const ProfileRepository().readAccount();
      session.user = null;
      await reading;
      expect(session.user, isNull);
    });
  });
}
