import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../models/chat.dart';
import '../data/chat_history_store.dart';
import '../data/chat_repository.dart';

/// A talk with Scoutly AI.
class ChatViewModel extends ViewModel {
  ChatViewModel({
    ChatRepository? chat,
    ChatHistoryStore history = const ChatHistoryStore(),
  })  : _chat = chat ?? ChatRepository(),
        _history = history;

  final ChatRepository _chat;
  final ChatHistoryStore _history;

  List<ChatMessage> get messages => _messages;
  final _messages = <ChatMessage>[];

  String _sessionId = _newId();
  String _language = 'ar';
  String _greeting = '';

  static String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  /// The language of the page and the words a talk begins with. The page is
  /// built after this, so nobody has to be told.
  void speak({required String language, required String greeting}) {
    _language = language;
    _greeting = greeting;
    switch (_messages) {
      case []:
        _greet();
      case [final only] when !only.isUser:
        _messages[0] = ChatMessage(
            text: greeting, isUser: false, timestamp: only.timestamp);
    }
  }

  void _greet() => _messages.add(
      ChatMessage(text: _greeting, isUser: false, timestamp: DateTime.now()));

  // Questions and answers

  /// The question that waits for its answer.
  ({String id, ChatMessage message})? _question;

  /// As much of its answer as is written.
  ChatMessage? _answer;

  bool get isAnswering => _question != null;

  /// Whether the first words of the answer are there.
  bool get isWriting => _answer != null;

  /// A question that got no answer, for [retry].
  ChatMessage? _unanswered;

  bool get hasFailed => _unanswered != null;

  /// What the server says about the failure.
  String? get error => _error;
  String? _error;

  Future<void> send(String text) async {
    final words = text.trim();
    if (words.isEmpty || isAnswering || isDisposed) return;
    final message =
        ChatMessage(text: words, isUser: true, timestamp: DateTime.now());
    final question = (id: _newId(), message: message);
    _question = question;
    _unanswered = null;
    _error = null;
    _messages.add(message);
    notifyListeners();

    // The customer may have stopped waiting, or asked something else.
    bool isOpen() => identical(_question?.message, message);

    ChatReply? reply;
    String? error;
    try {
      final result = await _chat.ask(
        words,
        sessionId: _sessionId,
        requestId: question.id,
        language: _language,
        onText: (part) {
          if (isOpen()) _write('${_answer?.text ?? ''}$part');
        },
      );
      reply = result.data;
      error = result.errorMessage;
    } catch (failure) {
      debugPrint('Scoutly AI did not answer: ${failure.runtimeType}');
    }
    if (!isOpen()) return;

    if (reply == null) {
      _unanswered = message;
      _error = error == null || error.isEmpty ? null : error;
    } else {
      _write(reply.text, reply: reply);
      await _trySave();
      if (!isOpen()) return;
    }
    _question = null;
    _answer = null;
    notifyListeners();
  }

  /// Shows [text] as the answer; [reply] is the whole of it.
  void _write(String text, {ChatReply? reply}) {
    final before = _answer;
    final answer = ChatMessage(
      text: text,
      isUser: false,
      timestamp: before?.timestamp ?? DateTime.now(),
      packageData: reply?.package,
      planData: reply?.plan,
    );
    if (before == null) {
      _messages.add(answer);
    } else {
      _messages[_messages.indexOf(before)] = answer;
    }
    _answer = answer;
    notifyListeners();
  }

  /// Asks the unanswered question again, in the place of the first time.
  Future<void> retry() async {
    final question = _unanswered;
    if (question == null || isAnswering) return;
    _messages.removeRange(_messages.indexOf(question), _messages.length);
    await send(question.text);
  }

  /// Takes the question back that waits for its answer.
  void cancel() {
    final question = _question;
    if (question == null) return;
    _messages
      ..remove(_answer)
      ..remove(question.message);
    _question = null;
    _answer = null;
    notifyListeners();
    unawaited(_chat.cancel(sessionId: _sessionId, requestId: question.id));
  }

  // Talks

  void startNew() {
    cancel();
    _begin(_newId(), const []);
    _greet();
    notifyListeners();
  }

  /// Goes on with a talk of the history.
  void open(ChatSession session) {
    cancel();
    _begin(session.id, session.messages);
    notifyListeners();
  }

  void _begin(String id, List<ChatMessage> messages) {
    _sessionId = id;
    _unanswered = null;
    _error = null;
    _messages
      ..clear()
      ..addAll(messages);
  }

  /// Keeps the day plan of [message], which is from an older version of the
  /// app: the plans of today are in `planData`.
  Future<void> saveItinerary(ChatMessage message) async {
    final index = _messages.indexOf(message);
    if (index < 0 || message.itineraryData == null) {
      throw StateError('This message has no day plan.');
    }
    if (message.isSavedItinerary) return;
    _messages[index] = message.saved();
    await _save();
    notifyListeners();
  }

  /// An answer that cannot be kept is still an answer.
  Future<void> _trySave() async {
    try {
      await _save();
    } catch (error) {
      debugPrint('The talk could not be saved: ${error.runtimeType}');
    }
  }

  static const _titleLength = 42;

  Future<void> _save() async {
    final first = _messages.where((message) => message.isUser).firstOrNull;
    if (first == null) return;
    await _history.save(ChatSession(
      id: _sessionId,
      title: first.text.length > _titleLength
          ? '${first.text.substring(0, _titleLength)}...'
          : first.text,
      savedAt: DateTime.now(),
      messages: List.of(_messages),
    ));
  }

  /// An answer that arrives later must not be kept: somebody else may have
  /// signed in by then.
  @override
  void dispose() {
    cancel();
    super.dispose();
  }
}
