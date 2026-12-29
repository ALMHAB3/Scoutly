import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/chatbot/logic/chatbot_controller.dart';

/// Scoutly AI that fails the first request, then answers.
class _FlakyChat implements HttpClientAdapter {
  int requests = 0;
  final requestBodies = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests++;
    final data = options.data;
    requestBodies.add(data is String
        ? jsonDecode(data) as Map<String, dynamic>
        : Map<String, dynamic>.from(data as Map));
    final sse = requests == 1
        ? 'event: error\ndata: {"message":"Scoutly AI is not configured."}\n\n'
        : 'event: token\ndata: {"text":"Ghadames is lovely."}\n\n'
            'event: done\ndata: {}\n\n';
    return ResponseBody(
      Stream.value(Uint8List.fromList(utf8.encode(sse))),
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a failed reply can be retried without repeating the message', () async {
    SharedPreferences.setMockInitialValues({'locale': 'en'});
    ApiService.instance.init();
    final server = _FlakyChat();
    ApiService.instance.httpClientAdapterForTesting = server;
    final chat = ChatbotController();

    await chat.sendMessage('Plan a trip to Ghadames');
    expect(server.requestBodies.single['language'], 'en');
    expect(chat.errorMessage, isNotNull);
    expect(chat.canRetry, isTrue);
    expect(chat.messages.where((m) => m.isUser), hasLength(1));

    await chat.retryLastMessage();
    expect(server.requests, 2);
    expect(server.requestBodies.last['language'], 'en');
    expect(chat.errorMessage, isNull);
    expect(chat.canRetry, isFalse);
    expect(chat.messages.where((m) => m.isUser), hasLength(1));
    expect(chat.messages.last.text, 'Ghadames is lovely.');
    chat.dispose();
  });
}
