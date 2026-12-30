import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/chatbot/data/chat_repository.dart';
import 'package:scoutly/features/chatbot/view_models/chat_view_model.dart';
import 'package:scoutly/models/chat.dart';

import 'fakes.dart';

void main() {
  late FakeChatRepository chat;
  late FakeChatHistoryStore history;
  late ChatViewModel model;

  setUp(() {
    chat = FakeChatRepository();
    history = FakeChatHistoryStore();
    model = ChatViewModel(chat: chat, history: history)
      ..speak(language: 'en', greeting: 'Hello');
    addTearDown(model.dispose);
  });

  List<String> texts() => [for (final m in model.messages) m.text];

  test('greets, and in the new language when it changes', () {
    expect(texts(), ['Hello']);
    expect(model.messages.single.isUser, isFalse);

    model.speak(language: 'ar', greeting: 'أهلًا');
    expect(texts(), ['أهلًا']);
  });

  test('a talk that began keeps its greeting', () async {
    await model.send('Tripoli');
    model.speak(language: 'ar', greeting: 'أهلًا');
    expect(texts().first, 'Hello');
  });

  test('sends a message and shows and saves the answer', () async {
    final answer = Completer<ApiResult<ChatReply>>();
    chat.onAsk = (_, __) => answer.future;
    final sent = model.send('  Tripoli ');
    expect(model.isAnswering, isTrue);
    expect(model.isWriting, isFalse);
    expect(texts(), ['Hello', 'Tripoli']);

    answer.complete(reply('A fine city', plan: {'days': <Object>[]}));
    await sent;
    expect(model.isAnswering, isFalse);
    expect(texts(), ['Hello', 'Tripoli', 'A fine city']);
    expect(model.messages.last.planData, {'days': <Object>[]});
    expect(chat.calls, ['ask en Tripoli']);
    expect(history.saved.single.title, 'Tripoli');
    expect(history.saved.single.messages, hasLength(3));
    expect(history.saved.single.id, chat.talks.single);
  });

  test('sends nothing without text or while an answer is on its way', () async {
    await model.send('  ');
    final answer = Completer<ApiResult<ChatReply>>();
    chat.onAsk = (_, __) => answer.future;
    unawaited(model.send('One'));
    await model.send('Two');
    expect(chat.calls, ['ask en One']);
  });

  test('shows the answer while it is written', () async {
    final answer = Completer<ApiResult<ChatReply>>();
    late void Function(String) write;
    chat.onAsk = (_, onText) {
      write = onText;
      return answer.future;
    };
    final sent = model.send('Tripoli');
    write('A fine');
    expect(model.isWriting, isTrue);
    write(' city');
    expect(texts(), ['Hello', 'Tripoli', 'A fine city']);

    answer.complete(reply('A fine city.'));
    await sent;
    expect(texts(), ['Hello', 'Tripoli', 'A fine city.']);
    expect(model.isWriting, isFalse);
  });

  test('a failed answer can be asked for again without repeating anything',
      () async {
    chat.onAsk = (_, onText) async {
      onText('Let me');
      return ApiResult.failure('Asleep');
    };
    await model.send('Tripoli');
    expect(model.hasFailed, isTrue);
    expect(model.error, 'Asleep');
    expect(texts(), ['Hello', 'Tripoli', 'Let me']);
    expect(history.saved, isEmpty);

    chat.onAsk = (message, _) async => reply('A fine city');
    await model.retry();
    expect(model.hasFailed, isFalse);
    expect(texts(), ['Hello', 'Tripoli', 'A fine city']);
    expect(chat.calls, ['ask en Tripoli', 'ask en Tripoli']);
  });

  test('an unexpected failure is told without the words of the server',
      () async {
    chat.onAsk = (_, __) => throw StateError('broken');
    await model.send('Tripoli');
    expect(model.hasFailed, isTrue);
    expect(model.error, isNull);
    expect(model.isAnswering, isFalse);
  });

  test('an answer that cannot be saved is still an answer', () async {
    history.isBroken = true;
    await model.send('Tripoli');
    expect(model.hasFailed, isFalse);
    expect(texts().last, 'About Tripoli');
  });

  test('cancelling takes the question and its answer back', () async {
    final answer = Completer<ApiResult<ChatReply>>();
    chat.onAsk = (_, onText) {
      onText('A fine');
      return answer.future;
    };
    final sent = model.send('Tripoli');
    model.cancel();
    expect(texts(), ['Hello']);
    expect(model.isAnswering, isFalse);
    expect(chat.calls, ['ask en Tripoli', 'cancel']);

    answer.complete(reply('A fine city'));
    await sent;
    expect(texts(), ['Hello']);
    expect(history.saved, isEmpty);

    model.cancel();
    expect(chat.calls, hasLength(2));
  });

  test('an answer after the page was closed is not kept', () async {
    final answer = Completer<ApiResult<ChatReply>>();
    chat.onAsk = (_, __) => answer.future;
    final closed = ChatViewModel(chat: chat, history: history);
    final sent = closed.send('Tripoli');
    closed.dispose();
    expect(chat.calls.last, 'cancel');
    answer.complete(reply('A fine city'));
    await sent;
    expect(history.saved, isEmpty);
  });

  test('a new talk begins with the greeting and is saved apart', () async {
    await model.send('Tripoli');
    model.startNew();
    expect(texts(), ['Hello']);
    await model.send('Benghazi');
    expect([for (final s in history.saved) s.title], ['Benghazi', 'Tripoli']);
  });

  test('an older talk goes on where it ended', () async {
    final old = ChatSession(
      id: '5',
      title: 'Sabha',
      savedAt: DateTime(2026),
      messages: [
        ChatMessage(text: 'Sabha', isUser: true, timestamp: DateTime(2026)),
      ],
    );
    model.open(old);
    expect(texts(), ['Sabha']);
    await model.send('More');
    expect(chat.talks, ['5']);
    expect(history.saved.single.messages, hasLength(3));
    expect(old.messages, hasLength(1));
  });

  test('the title of a long question is cut', () async {
    await model.send('x' * 60);
    expect(history.saved.single.title, '${'x' * 42}...');
  });

  test('saves a day plan of an older talk once', () async {
    model.open(ChatSession(
      id: '5',
      title: 'Plan',
      savedAt: DateTime(2026),
      messages: [
        ChatMessage(text: 'Plan', isUser: true, timestamp: DateTime(2026)),
        ChatMessage(
          text: 'Day 1',
          isUser: false,
          timestamp: DateTime(2026),
          isItinerary: true,
          itineraryData: const {'destination': 'Tripoli', 'days': <Object>[]},
        ),
      ],
    ));
    expect(model.messages.last.isItinerary, isTrue);
    expect(model.messages.last.isSavedItinerary, isFalse);

    await model.saveItinerary(model.messages.last);
    expect(model.messages.last.isSavedItinerary, isTrue);
    expect(history.saved.single.messages.last.isSavedItinerary, isTrue);
    expect(history.saved.single.messages.last.itineraryData!['destination'],
        'Tripoli');

    expect(() => model.saveItinerary(model.messages.first), throwsStateError);
  });
}
