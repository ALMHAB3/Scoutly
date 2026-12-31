import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Rates implements HttpClientAdapter {
  double euros = 0.5;
  bool isDown = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (isDown) {
      throw DioException.connectionError(
          requestOptions: options, reason: 'offline');
    }
    return ResponseBody.fromString(
      jsonEncode(options.path.endsWith('/lyd')
          ? {'rate': 6.4}
          : {
              'base': 'USD',
              'fetched_at': '2026-11-01T12:00:00Z',
              'rates': [
                {'quote': 'EUR', 'rate': euros, 'date': '2026-11-01'}
              ],
            }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType]
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('a pull reads the rates again, and keeps them without an answer',
      () async {
    SharedPreferences.setMockInitialValues({'selected_currency': 'EUR'});
    final server = _Rates();
    ApiClient.instance.httpClientAdapterForTesting = server;
    final currency = CurrencyService.instance;
    await currency.init();
    expect(currency.convert(10), 5);
    server.euros = 0.8;
    expect(await currency.refresh(), isTrue);
    expect(currency.convert(10), 8);
    server.isDown = true;
    expect(await currency.refresh(), isFalse);
    expect(currency.convert(10), 8);
  });
}
