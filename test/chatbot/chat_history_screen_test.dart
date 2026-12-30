import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/chatbot/view_models/chat_history_view_model.dart';
import 'package:scoutly/features/chatbot/views/chat_history_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/l10n/app_localizations_en.dart';
import 'package:scoutly/models/chat.dart';

import 'fakes.dart';

ChatSession _session(String id) => ChatSession(
    id: id, title: 'Talk $id', savedAt: DateTime(2026), messages: const []);

void main() {
  final en = AppLocalizationsEn();

  Future<ChatSession? Function()> open(
      WidgetTester tester, FakeChatHistoryStore store) async {
    ChatSession? chosen;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => chosen = await Navigator.push<ChatSession>(
            context,
            MaterialPageRoute(
              builder: (_) => ChatHistoryScreen(
                  create: () => ChatHistoryViewModel(history: store)),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => chosen;
  }

  testWidgets('a talk is chosen by a tap', (tester) async {
    final chosen = await open(
        tester, FakeChatHistoryStore([_session('1'), _session('2')]));
    await tester.tap(find.text('Talk 2'));
    await tester.pumpAndSettle();
    expect(chosen()!.id, '2');
  });

  testWidgets('swiping the last talk away leaves the empty page',
      (tester) async {
    final store = FakeChatHistoryStore([_session('1')]);
    await open(tester, store);
    await tester.drag(find.byType(Dismissible), const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(store.saved, isEmpty);
    expect(find.text(en.noChatHistory), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long press asks before it deletes', (tester) async {
    final store = FakeChatHistoryStore([_session('1'), _session('2')]);
    await open(tester, store);
    await tester.longPress(find.text('Talk 1'));
    await tester.pumpAndSettle();
    expect(find.text(en.chatDeleteTitle), findsOneWidget);
    await tester.tap(find.text(en.cancel));
    await tester.pumpAndSettle();
    expect(store.saved, hasLength(2));

    await tester.longPress(find.text('Talk 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.confirm));
    await tester.pumpAndSettle();
    expect(find.text('Talk 1'), findsNothing);
    expect(find.text(en.chatDeletedSuccess), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
