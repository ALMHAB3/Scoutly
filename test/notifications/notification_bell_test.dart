import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/home/view_models/home_view_model.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/features/notifications/views/widgets/notification_bell.dart';
import 'package:scoutly/features/trips/data/trips_repository.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/booking_model.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../home/fakes.dart';

/// The inbox on the server, which an administrator adds to.
class _Inbox implements HttpClientAdapter {
  final rows = <Map<String, dynamic>>[];
  int readings = 0;
  bool isDown = false;

  /// Runs once, after the list was made and before it arrives.
  Future<void> Function()? onTheWay;

  void add(int id) => rows.add({
        'id': id,
        'kind': 'booking',
        'title_en': 'Approved $id',
        'created_at': '2027-01-02T10:00:00Z',
        'is_read': false,
      });

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.method != 'GET') return ResponseBody.fromString('', 204);
    readings++;
    final answer = jsonEncode({'notifications': rows});
    final happening = onTheWay;
    onTheWay = null;
    await happening?.call();
    return ResponseBody.fromString(answer, isDown ? 503 : 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final store = NotificationsStore.instance;
  late _Inbox inbox;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    inbox = _Inbox();
    ApiClient.instance.httpClientAdapterForTesting = inbox;
    Session.instance.user = const UserModel(
        id: 7, name: 'Customer', email: 'bell@example.com', phone: '');
    store.clear();
  });
  tearDown(() {
    Session.instance.user = null;
    store.clear();
  });

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: NotificationBell()),
    ));
    await tester.pumpAndSettle();
  }

  void become(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);
  void leave(WidgetTester tester) => become(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
  void comeBack(WidgetTester tester) => become(tester, [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);

  testWidgets('a new notification shows within a minute', (tester) async {
    await show(tester);
    inbox.add(1);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    inbox.add(2);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('it shows at once when the customer comes back', (tester) async {
    await show(tester);
    leave(tester);
    inbox.add(1);
    comeBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('nothing is asked while the app is away', (tester) async {
    await show(tester);
    leave(tester);
    await tester.pump(const Duration(minutes: 10));
    expect(inbox.readings, 0);
    comeBack(tester);
    await tester.pumpAndSettle();
    expect(inbox.readings, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(inbox.readings, 2);
  });

  testWidgets('nothing is asked for a guest', (tester) async {
    Session.instance.user = null;
    await show(tester);
    await tester.pump(const Duration(minutes: 3));
    expect(inbox.readings, 0);
  });

  test('a cancelled booking is told at once', () async {
    await store.load();
    inbox.add(1);
    final result = await const TripsRepository().cancelBooking(BookingModel
        .fromJson(const {'id': 9, 'type': 'hotel', 'title': 'Hotel'}));
    expect(result.isSuccess, isTrue);
    await pumpEventQueue();
    expect(store.unreadCount, 1);
  });

  test('a pull on the home page reads the inbox too', () async {
    final home = HomeViewModel(
        home: FakeHomeRepository()
          ..storedOffers = ApiResult.success([offer('a')]));
    addTearDown(home.dispose);
    await home.load();
    expect(inbox.readings, 0, reason: 'the start of the app reads it already');
    inbox.add(1);
    expect(await home.refresh(), isTrue);
    expect(store.unreadCount, 1);
    expect(home.offers, hasLength(1));
    inbox.isDown = true;
    expect(await home.refresh(), isFalse);
    expect(store.unreadCount, 1);
  });

  test('the list stays while it is read again', () async {
    inbox.add(1);
    await store.load();
    inbox.add(2);
    final shown = <int>[];
    void note() => shown.add(store.all.length);
    store.addListener(note);
    addTearDown(() => store.removeListener(note));
    await store.load();
    expect(shown, [2]);
  });

  test('what was opened meanwhile stays read', () async {
    inbox.add(1);
    await store.load();
    inbox.onTheWay = () => store.markRead('server-1');
    await store.refresh();
    expect(store.unreadCount, 0);
    inbox.add(2);
    await store.refresh();
    inbox.onTheWay = store.markAllRead;
    await store.refresh();
    expect(store.unreadCount, 0);
  });
}
