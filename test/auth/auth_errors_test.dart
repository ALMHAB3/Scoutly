import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/features/auth/data/auth_repository.dart';

class _ErrorAdapter implements HttpClientAdapter {
  _ErrorAdapter(this.response);

  final Map<String, dynamic> response;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(response),
      422,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('registration shows the server email conflict in Arabic', () async {
    ApiClient.instance.httpClientAdapterForTesting = _ErrorAdapter({
      'message': 'The given data was invalid.',
      'errors': {
        'email': ['The email has already been taken.'],
      },
    });

    final result = await const AuthRepository().register(
      name: 'New User',
      email: 'existing@example.com',
      phone: '+218900000000',
      password: 'StrongPass123',
    );

    expect(result.isFailure, isTrue);
    expect(
      result.errorMessage,
      'هذا البريد الإلكتروني مسجل في Scoutly بالفعل. سجّل الدخول أو استخدم بريداً آخر.',
    );
  });

  test('login shows wrong credentials clearly in Arabic', () async {
    ApiClient.instance.httpClientAdapterForTesting = _ErrorAdapter({
      'message': 'The given data was invalid.',
      'errors': {
        'email': ['The provided credentials are incorrect.'],
      },
    });

    final result = await const AuthRepository().signIn(
      email: 'existing@example.com',
      password: 'WrongPassword123',
    );

    expect(result.isFailure, isTrue);
    expect(
      result.errorMessage,
      'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
    );
  });
}
