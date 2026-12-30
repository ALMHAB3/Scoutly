import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:scoutly/features/chatbot/data/chat_repository.dart';
import 'package:scoutly/features/chatbot/view_models/chat_view_model.dart';
import 'package:scoutly/features/chatbot/views/chatbot_screen.dart';
import 'package:scoutly/features/chatbot/views/package_checkout_screen.dart';
import 'package:scoutly/features/chatbot/views/widgets/package_card.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/l10n/app_localizations_en.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  final en = AppLocalizationsEn();
  late FakeChatRepository chat;
  late FakeChatHistoryStore history;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CurrencyService.instance.selectCode('USD');
    chat = FakeChatRepository();
    history = FakeChatHistoryStore();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: ChatbotScreen(
          create: () => ChatViewModel(chat: chat, history: history)),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> say(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.byTooltip(en.chatbotSend));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('greets and shows an answer', (tester) async {
    await open(tester);
    expect(find.text(en.chatbotWelcome), findsOneWidget);
    expect(find.text(en.chatOnlineStatus), findsOneWidget);
    await say(tester, 'Tripoli');
    expect(find.text('Tripoli'), findsOneWidget);
    expect(find.text('About Tripoli'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
  });

  testWidgets('an answer on its way can be stopped', (tester) async {
    await open(tester);
    final answer = Completer<ApiResult<ChatReply>>();
    chat.onAsk = (_, __) => answer.future;
    await say(tester, 'Tripoli');
    await tester.tap(find.byTooltip(en.cancel));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Tripoli'), findsNothing);
    expect(chat.calls.last, 'cancel');
  });

  testWidgets('a failure can be tried again', (tester) async {
    await open(tester);
    chat.onAsk = (_, __) => throw StateError('broken');
    await say(tester, 'Tripoli');
    expect(find.text(en.chatConnectionError), findsOneWidget);
    expect(find.text(en.chatUnavailableStatus), findsOneWidget);
    chat.onAsk = (_, __) async => reply('A fine city');
    await tester.tap(find.text(en.tryAgain));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('A fine city'), findsOneWidget);
    expect(find.text(en.chatOnlineStatus), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('a package can be changed and confirmed', (tester) async {
    await open(tester);
    chat.onAsk = (_, __) async => reply('Here',
        package: packageJson([packageItem('hotel', price: 268.8)]));
    await say(tester, 'A hotel');
    await tester.tap(find.byKey(const ValueKey('package-change')));
    await tester.pump(const Duration(seconds: 1));
    expect(chat.calls.last, 'ask en ${en.packageChangeRequest}');
    expect(find.byType(PackageCard), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('package-confirm')).last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PackageCheckoutScreen), findsOneWidget);
  });

  testWidgets('a new talk is asked about and opened from the history again',
      (tester) async {
    await open(tester);
    await say(tester, 'Tripoli');
    await tester.tap(find.byTooltip(en.newChat));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text(en.confirm));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Tripoli'), findsNothing);
    expect(history.saved, hasLength(1));
  });
}
