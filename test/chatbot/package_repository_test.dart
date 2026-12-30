import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/booking/booking_changes.dart';
import 'package:scoutly/features/chatbot/data/package_repository.dart';
import 'package:scoutly/models/package_booking.dart';
import 'package:scoutly/models/travel_package_proposal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class _Server implements HttpClientAdapter {
  int status = 200;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromString(
          jsonEncode({'code': 'PACKAGE_PRICE_CHANGED'}), status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          });

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Server server;
  var changes = 0;
  void count() => changes++;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapterForTesting = server = _Server();
    changes = 0;
    BookingChanges.instance.addListener(count);
  });
  tearDown(() => BookingChanges.instance.removeListener(count));

  Future<PackageOutcome?> confirm() async =>
      (await const PackageRepository().confirm(PackageBookingDraft(
        proposal: package([packageItem('hotel')]),
        flights: const [],
        charge: (amount: 100, currency: 'USD'),
        language: 'en',
      )))
          .data;

  test('a booked package tells My Trips that something changed', () async {
    expect((await confirm())!.ok, isTrue);
    expect(changes, 1);
  });

  test('a package with a new price is not booked', () async {
    server.status = 409;
    final outcome = await confirm();
    expect(outcome!.ok, isFalse);
    expect(changes, 0);
  });
}
