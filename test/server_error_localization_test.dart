import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/api_errors.dart';
import 'package:scoutly/features/transfers/data/transfers_repository.dart';
import 'package:scoutly/global_widgets/locale_controller.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/transfer_model.dart';

/// Answers every request with one fixed status and JSON body.
class _FixedReply implements HttpClientAdapter {
  int status = 200;
  Object body = const {};

  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

final _transfer = TransferModel(
  id: 't1',
  vehicleType: 'sedan',
  vehicleName: 'Sedan',
  maxPassengers: 4,
  maxLuggage: 2,
  price: 30,
  pickupLocation: 'Tripoli',
  dropoffLocation: 'Airport',
  pickupTime: DateTime(2035, 1, 1, 10),
  durationMinutes: 40,
  providerName: 'Taxi',
);

Future<String?> _transferError() async => (await const TransfersRepository()
        .book(_transfer, passengers: 9, reference: 'r1'))
    .errorMessage;

void main() {
  late _FixedReply server;
  final ar = lookupAppLocalizations(const Locale('ar'));
  final en = lookupAppLocalizations(const Locale('en'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _FixedReply();
    ApiClient.instance.httpClientAdapterForTesting = server;
  });

  tearDown(() => LocaleController.instance.setLocale(const Locale('ar')));

  test('every server error code has a text in both languages', () {
    const codes = [
      'Unauthenticated',
      'BOOKING_SCHEDULE_CONFLICT',
      'FLIGHT_SCHEDULE_CONFLICT',
      'TAXI_SCHEDULE_CONFLICT',
      'CAR_SOLD_OUT',
      'HOTEL_SOLD_OUT',
      'PACKAGE_ITEM_UNAVAILABLE',
      'PACKAGE_PRICE_CHANGED',
      'PAYMENT_REQUIRED',
      'PAYMENT_AMOUNT_MISMATCH',
      'PAYMENT_AMOUNT_TOO_LOW',
      'PAYMENT_ATTEMPT_FAILED',
      'PAYMENT_GATEWAY_ERROR',
      'GATEWAY_UNREACHABLE',
      'INVALID_RESPONSE',
      'TRANSFER_TOO_MANY_PASSENGERS',
    ];
    final arabic = RegExp(r'[؀-ۿ]');
    for (final code in codes) {
      final arText = serverErrorText(code, ar);
      final enText = serverErrorText(code, en);
      expect(arText, isNotNull, reason: code);
      expect(arabic.hasMatch(arText!), isTrue, reason: code);
      expect(enText, isNotNull, reason: code);
      expect(arabic.hasMatch(enText!), isFalse, reason: code);
      expect(enText, isNot(contains('_')), reason: code);
    }
    expect(serverErrorText('Listing not found', en), isNull);
  });

  test('an error code from the server is shown in the chosen language',
      () async {
    server
      ..status = 422
      ..body = {'message': 'TRANSFER_TOO_MANY_PASSENGERS'};

    await LocaleController.instance.setLocale(const Locale('ar'));
    expect(await _transferError(), ar.errorTransferTooManyPassengers);

    await LocaleController.instance.setLocale(const Locale('en'));
    expect(await _transferError(), en.errorTransferTooManyPassengers);
  });

  test('server sentences are kept only when they match the language',
      () async {
    server
      ..status = 404
      ..body = {'message': 'Listing not found'};

    await LocaleController.instance.setLocale(const Locale('en'));
    expect(await _transferError(), 'Listing not found');

    await LocaleController.instance.setLocale(const Locale('ar'));
    expect(await _transferError(), ar.errorNotAvailable);
  });

  test('an unknown code falls back to the status text, not the raw code',
      () async {
    server
      ..status = 409
      ..body = {'message': 'SOME_NEW_CODE'};

    await LocaleController.instance.setLocale(const Locale('en'));
    expect(await _transferError(), en.errorConflict);
  });

  test('unexpected errors never show their technical text', () {
    expect(userErrorText(const FormatException('Invalid flight fare')),
        lookupAppLocalizations(LocaleController.instance.locale).genericError);
    expect(userErrorText(const UserFacingException('مرحبا')), 'مرحبا');
  });
}
