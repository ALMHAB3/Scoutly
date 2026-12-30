import 'package:dio/dio.dart';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import 'chat_location.dart';
import 'offline_chat.dart';

/// An answer of Scoutly AI. A travel package or a day plan can come with it;
/// `itinerary` is a plan that the offline demo wrote in its text.
typedef ChatReply = ({
  String text,
  Map<String, dynamic>? package,
  Map<String, dynamic>? plan,
  Map<String, dynamic>? itinerary,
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
    if (ApiService.useMockMode) return _askOffline(message, language);
    final stop = _open[requestId] = CancelToken();
    try {
      final aboutLocation = asksAboutLocation(message);
      Map<String, dynamic>? package, plan;
      final answer = await ApiService.instance.sendChatMessage(
        message: message,
        sessionId: sessionId,
        language: language,
        requestId: requestId,
        locationRequested: aboutLocation,
        currentLocation: aboutLocation ? await allowedLocation() : null,
        cancelToken: stop,
        onChunk: onText,
        onPackage: (sent) => package = sent,
        onItinerary: (sent) => plan = sent,
      );
      final text = answer.data;
      return answer.isFailure || text == null
          ? ApiResult.failure(answer.errorMessage ?? '')
          : ApiResult.success(
              (text: text, package: package, plan: plan, itinerary: null));
    } finally {
      _open.remove(requestId);
    }
  }

  Future<ApiResult<ChatReply>> _askOffline(
      String message, String language) async {
    final text = await offlineReply(message, language: language);
    return ApiResult.success((
      text: text,
      package: null,
      plan: null,
      itinerary: asksForItinerary(message)
          ? itineraryOf(text, requestedDestination: message)
          : null,
    ));
  }

  /// Stops waiting for an answer and tells the server to stop as well.
  Future<void> cancel(
      {required String sessionId, required String requestId}) async {
    _open.remove(requestId)?.cancel('Cancelled by user');
    if (ApiService.useMockMode) return;
    await ApiService.instance
        .cancelChatMessage(sessionId: sessionId, requestId: requestId);
  }
}
