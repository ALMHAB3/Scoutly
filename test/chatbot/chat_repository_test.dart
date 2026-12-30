import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/chatbot/data/chat_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Scoutly AI, answering with [events]; null never answers.
class _Chat implements HttpClientAdapter {
  String? events = 'event: token\ndata: {"text":"Ghadames "}\n\n'
      'event: token\ndata: {"text":"is lovely."}\n\n'
      'event: done\ndata: {}\n\n';
  final sent = <(String, Map<String, dynamic>)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sent.add((options.path, Map<String, dynamic>.from(options.data as Map)));
    final events = options.path.endsWith('/cancel') ? '{}' : this.events;
    if (events == null) await cancelFuture;
    return ResponseBody(
      Stream.value(Uint8List.fromList(utf8.encode(events ?? ''))),
      200,
      headers: {
        Headers.contentTypeHeader: [
          events == '{}' ? 'application/json' : 'text/event-stream'
        ],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Position extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.whileInUse;

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<Position> getCurrentPosition(
          {LocationSettings? locationSettings}) async =>
      Position(
        latitude: 32.1,
        longitude: 20.2,
        timestamp: DateTime(2026),
        accuracy: 1,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Chat server;
  late _Position position;
  late ChatRepository chat;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.instance.init();
    server = _Chat();
    ApiService.instance.httpClientAdapterForTesting = server;
    GeolocatorPlatform.instance = position = _Position();
    chat = ChatRepository();
  });

  Future<(ChatReply?, String?, List<String>)> ask(String message,
      {String language = 'en'}) async {
    final parts = <String>[];
    final result = await chat.ask(message,
        sessionId: '5', requestId: '6', language: language, onText: parts.add);
    return (result.data, result.errorMessage, parts);
  }

  test('sends the message and passes the answer on as it is written', () async {
    final (reply, _, parts) = await ask('Ghadames', language: 'ar');
    final (path, sent) = server.sent.single;
    expect(path, '/ai/chat');
    expect(sent, {
      'message': 'Ghadames',
      'session_id': '5',
      'language': 'ar',
      'request_id': '6',
    });
    expect(parts, ['Ghadames ', 'is lovely.']);
    expect(reply!.text, 'Ghadames is lovely.');
    expect(reply.package, isNull);
    expect(reply.plan, isNull);
    expect(reply.itinerary, isNull);
  });

  test('a package and a day plan come with the answer', () async {
    server.events = 'event: package\ndata: {"package_id":"p"}\n\n'
        'event: itinerary\ndata: {"type":"itinerary"}\n\n${server.events}';
    final (reply, _, _) = await ask('Trip');
    expect(reply!.package, {'package_id': 'p'});
    expect(reply.plan, {'type': 'itinerary'});
  });

  test('a plan written in the text of an answer is not taken for data',
      () async {
    server.events = 'event: token\ndata: {"text":"Day 1 | Old Town\\n- X"}\n\n'
        'event: done\ndata: {}\n\n';
    final (reply, _, _) = await ask('Give me an itinerary for Misrata');
    expect(reply!.itinerary, isNull);
  });

  test('a failure is told', () async {
    server.events =
        'event: error\ndata: {"message":"Scoutly AI is not configured."}\n\n';
    final (reply, error, _) = await ask('Ghadames');
    expect(reply, isNull);
    expect(error, isNotNull);
  });

  test('says where the customer is only when they ask about it', () async {
    await ask('What is near me?');
    final (_, sent) = server.sent.single;
    expect(sent['location_requested'], isTrue);
    expect(sent['current_location'],
        allOf(containsPair('latitude', 32.1), containsPair('longitude', 20.2)));
  });

  test('never asks for the permission to know the place', () async {
    position.permission = LocationPermission.denied;
    await ask('أين أنا؟');
    final (_, sent) = server.sent.single;
    expect(sent['location_requested'], isTrue);
    expect(sent.containsKey('current_location'), isFalse);
  });

  test('cancelling ends the request here and on the server', () async {
    server.events = null;
    final asked = ask('Ghadames');
    await Future<void>.delayed(Duration.zero);
    await chat.cancel(sessionId: '5', requestId: '6');
    final (reply, _, _) = await asked;
    expect(reply, isNull);
    final (path, sent) = server.sent.last;
    expect(path, '/ai/chat/cancel');
    expect(sent, {'session_id': '5', 'request_id': '6'});
  });
}
