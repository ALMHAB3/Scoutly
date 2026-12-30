import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/features/chatbot/views/widgets/itinerary_plan_card.dart';
import 'package:scoutly/features/trips/view_models/my_trips_view_model.dart';
import 'package:scoutly/features/trips/views/my_trips_screen.dart';
import 'package:scoutly/features/trips/views/plan_trip_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/routes/app_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'trips/fakes.dart';

class _Server implements HttpClientAdapter {
  Map<String, dynamic>? preferences = {
    'budget_level': 'budget',
    'travel_pace': 'relaxed',
    'trip_duration_days': 7,
    'interests': ['history', 'nature'],
    'preferred_destination': 'مصراتة',
  };
  int planStatus = 200;
  Object planBody =
      jsonDecode(File('test/fixtures/itinerary_plan.json').readAsStringSync())
          as Object;
  final asked = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.path.endsWith('/itineraries/plan')) {
      asked.add(Map<String, dynamic>.from(options.data as Map));
      return _json(planBody, planStatus);
    }
    return preferences == null
        ? _json({'message': 'down'}, 500)
        : _json({'preferences': preferences}, 200);
  }

  ResponseBody _json(Object body, int status) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Server server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    server = _Server();
    ApiClient.instance.httpClientAdapterForTesting = server;
  });

  Future<void> open(WidgetTester tester, {String language = 'ar'}) async {
    tester.view.physicalSize = const Size(400, 3400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const PlanTripScreen(showTiles: false),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> create(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('plan-trip-create')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  // Lets the message on top close, so that no timer is left.
  Future<void> closeMessages(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }

  testWidgets('saved preferences fill the form but the days are asked for',
      (tester) async {
    await open(tester);
    expect(find.text('مصراتة'), findsOneWidget);

    await create(tester);
    expect(server.asked, isEmpty);
    expect(find.text('اختر المدينة وعدد الأيام أولًا'), findsOneWidget);
    await closeMessages(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, '2'));
    await tester.pump();
    await create(tester);
    expect(server.asked.single, {
      'city': 'Misrata',
      'days': 2,
      'interests': ['history', 'nature'],
      'budget': 'budget',
      'pace': 'relaxed',
    });
    expect(find.byType(ItineraryPlanCard), findsOneWidget);
    expect(find.text('حفظ الخطة'), findsOneWidget);

    // Another choice removes the plan that no longer belongs to the form.
    await tester.tap(find.widgetWithText(FilterChip, 'الطبيعة'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'التاريخ'));
    await tester.pump();
    expect(find.byType(ItineraryPlanCard), findsNothing);
    await create(tester);
    expect(server.asked.last['interests'], isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('works without saved preferences and sends the chosen date',
      (tester) async {
    server.preferences = null;
    await open(tester, language: 'en');
    await tester.tap(find.byKey(const ValueKey('plan-trip-city')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Benghazi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '1'));
    await tester.tap(find.text('Choose a date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await create(tester);
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    expect(server.asked.single['city'], 'Benghazi');
    expect(server.asked.single['start_date'],
        '${now.year}-${two(now.month)}-${two(now.day)}');
  });

  testWidgets('a saved plan is found again and can be deleted', (tester) async {
    await open(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '2'));
    await create(tester);
    await tester.tap(find.byKey(const ValueKey('plan-trip-save')));
    await tester.pumpAndSettle();
    expect(find.text('تم حفظ الخطة'), findsWidgets);
    await closeMessages(tester);
    // The same plan is not kept twice.
    await tester.tap(find.byKey(const ValueKey('plan-trip-save')));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('plan-trip-saved')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    await tester.tap(find.textContaining('السياحي'));
    await tester.pumpAndSettle();
    expect(find.byType(ItineraryPlanCard), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('saved-plan-delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد خطط محفوظة'), findsOneWidget);

    // Back at the plan, it can be kept again.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('حفظ الخطة'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('plan-trip-save')));
    await tester.pumpAndSettle();
    expect(find.text('تم حفظ الخطة'), findsWidgets);
    await closeMessages(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says why there is no plan', (tester) async {
    server.planBody = {
      'type': 'itinerary',
      'status': 'empty',
      'days': [],
      'warnings': [
        {
          'code': 'NO_MATCHING_PLACES',
          'message': {'en': 'Nothing matches.', 'ar': 'لا يوجد ما يناسبك.'},
        },
      ],
    };
    await open(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '1'));
    await create(tester);
    expect(find.text('تعذر إعداد خطة'), findsOneWidget);
    expect(find.text('لا يوجد ما يناسبك.'), findsOneWidget);
  });

  testWidgets('explains that today is already over', (tester) async {
    server.planStatus = 422;
    server.planBody = {
      'message':
          'Today is already over for this plan; choose a later start_date',
    };
    await open(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '1'));
    await create(tester);
    expect(find.byType(ItineraryPlanCard), findsNothing);
    // The message follows the language of the app settings.
    expect(find.textContaining(RegExp('Today is over|انتهى وقت اليوم')),
        findsOneWidget);
    await closeMessages(tester);
  });

  testWidgets('My Trips opens the plan form', (tester) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      home: MyTripsScreen(
        create: () => MyTripsViewModel(trips: FakeTripsRepository()),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('plan-trip-card')));
    await tester.pumpAndSettle();
    expect(find.byType(PlanTripScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
