import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/chatbot/logic/chatbot_controller.dart';
import 'package:scoutly/features/chatbot/presentation/widgets/itinerary_plan_card.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/itinerary_plan.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A plan the server really returned for one day in Misrata.
Map<String, dynamic> _planJson() =>
    jsonDecode(File('test/fixtures/itinerary_plan.json').readAsStringSync())
        as Map<String, dynamic>;

class _Chat implements HttpClientAdapter {
  final String events;
  _Chat(this.events);

  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody(
        Stream.value(Uint8List.fromList(utf8.encode(events))),
        200,
        headers: {
          Headers.contentTypeHeader: ['text/event-stream'],
        },
      );

  @override
  void close({bool force = false}) {}
}

Widget _app(String language, Widget child) => MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.instance.init();
  });

  test('the plan event reaches the chat and is restored from the history',
      () async {
    ApiService.instance.httpClientAdapterForTesting =
        _Chat('event: token\ndata: {"text":"Here is your day."}\n\n'
            'event: itinerary\ndata: ${jsonEncode(_planJson())}\n\n'
            'event: done\ndata: {}\n\n');
    final chat = ChatbotController();
    addTearDown(chat.dispose);

    await chat.sendMessage('Plan a day in Misrata');

    expect(chat.errorMessage, isNull);
    expect(chat.messages.last.text, 'Here is your day.');
    expect(chat.messages.last.plan!.stopCount, 4);

    final restored = (await ChatbotController.loadHistory()).first;
    expect(restored.messages.last.plan!.days.single.stops.first.id,
        'guide-misrata-prefettura');
  });

  test('a plan written in the reply text is not shown as a card', () async {
    ApiService.instance.httpClientAdapterForTesting =
        _Chat('event: token\ndata: {"text":"Day 1 | Old Town\\n- A place"}\n\n'
            'event: done\ndata: {}\n\n');
    final chat = ChatbotController();
    addTearDown(chat.dispose);
    await chat.sendMessage('Give me an itinerary for Misrata');
    expect(chat.messages.last.isItinerary, isFalse);
    expect(chat.messages.last.plan, isNull);
  });

  test('older saved text itineraries are still itineraries', () {
    final old = ChatMessage.fromJson({
      'text': 'Day 1 | Tripoli',
      'is_user': false,
      'timestamp': '2026-01-01T00:00:00.000Z',
      'is_itinerary': true,
      'itinerary_data': {
        'days': [
          {
            'title': 'Day 1 | Tripoli',
            'activities': ['Visit the old city'],
          },
        ],
      },
      'is_saved_itinerary': true,
    });
    expect(old.isItinerary, isTrue);
    expect(old.itineraryData!['days'], hasLength(1));
    expect(old.plan, isNull);
    expect(old.toJson().containsKey('plan_data'), isFalse);
  });

  test('broken or empty plans are ignored', () {
    expect(ItineraryPlan.tryParse(null), isNull);
    expect(ItineraryPlan.tryParse({'type': 'itinerary', 'days': []}), isNull);
    expect(
      ItineraryPlan.tryParse({
        'type': 'itinerary',
        'days': [
          {
            'day': 1,
            'stops': [
              {'id': 'x'}
            ],
          },
        ],
      }),
      isNull,
    );
  });

  testWidgets('shows times, travel, warnings and the reason for a place',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(
        'en', ItineraryPlanCard(plan: ItineraryPlan.tryParse(_planJson())!)));

    expect(find.text('Al-Aali Mosque'), findsOneWidget);
    expect(find.textContaining('10:04 – 10:34'), findsOneWidget);
    expect(find.text('Drive: 2 min · 1.0 km'), findsOneWidget);
    expect(find.text('Within its known opening hours'), findsOneWidget);
    expect(find.text('Confirm the opening hours'), findsNWidgets(3));
    expect(find.textContaining('Opening hours are not known for 3 stops'),
        findsOneWidget);
    expect(find.textContaining('OpenStreetMap'), findsOneWidget);

    expect(find.text('Your interests'), findsNothing);
    final why =
        find.byKey(const ValueKey('plan-why-guide-misrata-aali-mosque'));
    expect(tester.getSize(why).height, greaterThanOrEqualTo(48));
    await tester.tap(why);
    await tester.pump();
    expect(find.textContaining('Matches your interest in culture'),
        findsOneWidget);
    expect(find.textContaining('45 / 45'), findsOneWidget);
    expect(find.text('No data'), findsOneWidget);

    await tester.tap(find.text('Places left out (1)'));
    await tester.pump();
    expect(find.textContaining('Qasr Ahmed Lighthouse: Not scheduled'),
        findsOneWidget);
  });

  testWidgets('draws the day on the map from the start point in order',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    List<(double, double)>? asked;
    await tester.pumpWidget(_app(
      'en',
      ItineraryPlanCard(
        plan: ItineraryPlan.tryParse(_planJson())!,
        showTiles: false,
        routeLoader: (points) async {
          asked = points;
          return points;
        },
      ),
    ));
    final button = find.byKey(const ValueKey('plan-map-1'));
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(asked, hasLength(5));
    expect(asked!.first, (32.3754, 15.0925));
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Hide the map'), findsOneWidget);
  });

  testWidgets('the Arabic card is right to left and labels estimated travel',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final json = _planJson()..['travel_source'] = 'estimated';
    await tester.pumpWidget(
        _app('ar', ItineraryPlanCard(plan: ItineraryPlan.tryParse(json)!)));
    expect(find.text('الجامع العالي'), findsOneWidget);
    expect(find.textContaining('الطريق (تقديري)'), findsNWidgets(4));
    expect(find.text('عرض المسار على الخريطة'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('الجامع العالي'))),
        TextDirection.rtl);
  });
}
