import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/api/api_client.dart';
import '../../../core/services/api_result.dart';
import 'chat_location.dart';

/// An answer of Scoutly AI. A travel package or a day plan can come with it.
typedef ChatReply = ({
  String text,
  Map<String, dynamic>? package,
  Map<String, dynamic>? plan,
});

/// Scoutly AI on the server.
class ChatRepository {
  /// The requests that can still be stopped, by their number.
  final _open = <String, CancelToken>{};

  /// Sends [message]; [onText] gets the answer piece by piece.
  Future<ApiResult<ChatReply>> ask(
    String message, {
    required String sessionId,
    required String requestId,
    required String language,
    required void Function(String text) onText,
  }) async {
    final stop = _open[requestId] = CancelToken();
    try {
      final aboutLocation = asksAboutLocation(message);
      final location = aboutLocation ? await allowedLocation() : null;
      return await ApiClient.instance.request((http) async {
        final answer = await http.post<ResponseBody>(
          '/ai/chat',
          data: {
            'message': message,
            'session_id': sessionId,
            'language': language,
            'request_id': requestId,
            if (aboutLocation) 'location_requested': true,
            if (location != null) 'current_location': location,
          },
          options: Options(
            responseType: ResponseType.stream,
            headers: {'Accept': 'text/event-stream, application/json'},
            receiveTimeout: const Duration(seconds: 150),
            sendTimeout: const Duration(seconds: 20),
          ),
          cancelToken: stop,
        );
        return _read(answer.data!, onText);
      });
    } finally {
      _open.remove(requestId);
    }
  }

  /// Puts an answer together from its events: lines with the kind and the
  /// data of each, and an empty line after it.
  static Future<ChatReply> _read(
      ResponseBody answer, void Function(String text) onText) async {
    final text = StringBuffer();
    Map<String, dynamic>? package, plan;
    String? failure;
    var isComplete = false;

    void take(String kind, Object? data) {
      if (data is! Map<String, dynamic>) return;
      switch (kind) {
        case 'token':
          if (data['text'] case final String part) {
            text.write(part);
            onText(part);
          }
        case 'package':
          package = data;
        case 'itinerary':
          plan = data;
        case 'error':
          if (data['message'] case final String reason) failure = reason;
        case 'done':
          isComplete = true;
      }
    }

    var kind = '';
    final data = <String>[];
    void endOfEvent() {
      if (data.isEmpty) return;
      take(kind, jsonDecode(data.join('\n')));
      kind = '';
      data.clear();
    }

    final lines = answer.stream
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (line.isEmpty) {
        endOfEvent();
      } else if (line.startsWith('event:')) {
        kind = line.substring('event:'.length).trim();
      } else if (line.startsWith('data:')) {
        data.add(line.substring('data:'.length).trimLeft());
      }
    }
    endOfEvent();

    if (failure != null) throw Exception(failure);
    if (!isComplete) {
      throw const FormatException(
          'Scoutly ended the answer before it was complete');
    }
    return (text: text.toString(), package: package, plan: plan);
  }

  /// Stops waiting for an answer and tells the server to stop as well.
  Future<void> cancel(
      {required String sessionId, required String requestId}) async {
    _open.remove(requestId)?.cancel('Cancelled by user');
    await ApiClient.instance.send((http) => http.post('/ai/chat/cancel',
        data: {'session_id': sessionId, 'request_id': requestId}));
  }
}
