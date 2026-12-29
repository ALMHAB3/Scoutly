import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/home/data/home_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'locations.dart';

void main() {
  test('the nearest airport follows the location of the phone', () async {
    const home = HomeRepository(location: InTripoli());
    expect((await home.nearestAirport())?.code, 'MJI');
  });

  test('without the location there is none, and no error', () async {
    const home = HomeRepository(location: NoLocation());
    expect(await home.nearestAirport(), isNull);
  });

  test('a picture of the server gets its address, others stay', () {
    const home = HomeRepository();
    expect(home.pictureUrl('https://cdn.example.com/a.jpg'),
        'https://cdn.example.com/a.jpg');
    expect(home.pictureUrl('/api/media/1'), endsWith('/api/media/1'));
    expect(home.pictureUrl('/api/media/1'), isNot('/api/media/1'));
  });

  group('offers', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late _Server server;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      ApiService.instance.httpClientAdapterForTesting = server = _Server();
    });

    test("are the partners' and the administrator's", () async {
      server.partnerItems = [
        {'id': 'p'}
      ];
      final result = await const HomeRepository().offers();
      expect([for (final offer in result.data!) offer.id], ['p', 'a']);
    });

    test('that cannot be read are a failure, not an error', () async {
      server.partnerItems = ['not an offer'];
      final result = await const HomeRepository().offers();
      expect(result.isFailure, isTrue);
      expect(result.errorMessage, isNotEmpty);
    });
  });
}

class _Server implements HttpClientAdapter {
  List<Object> partnerItems = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromString(
        jsonEncode(options.path == '/offers'
            ? {
                'offers': [
                  {'id': 'a'}
                ]
              }
            : {'items': partnerItems}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}
