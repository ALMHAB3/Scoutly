import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/services/phone_messaging.dart';
import 'package:scoutly/core/services/push_notification_service.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/models/notification_item.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_phone.dart';

/// Keeps the requests; its inbox has one notification.
class _Server implements HttpClientAdapter {
  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add([
      options.method,
      options.uri.path.split('/api').last,
      if (options.data != null) jsonEncode(options.data),
    ].join(' '));
    return ResponseBody.fromString(
        '{"notifications":[{"id": 12, "kind": "booking", "title_en": "News",'
        ' "created_at": "2027-01-02T10:00:00Z", "is_read": false}]}',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        });
  }

  @override
  void close({bool force = false}) {}
}

UserModel _account(String role) => UserModel(
    id: 7,
    name: 'x',
    email: '$role@example.com',
    phone: '',
    role: role,
    partnerId: 1);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakePhone phone;
  late _Server server;
  late PushNotificationService messages;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    ApiClient.instance.httpClientAdapterForTesting = server;
    NotificationsStore.instance.clear();
    phone = FakePhone();
    messages = PushNotificationService(phone);
  });
  tearDown(() {
    Session.instance.user = null;
    NotificationsStore.instance.clear();
  });

  const registered =
      'POST /users/fcm-token {"token":"phone-1","platform":"android"}';

  test('the phone is registered once an account is signed in', () async {
    await messages.initialize();
    await messages.syncTokenWithBackend();
    expect(server.requests, isEmpty);
    // Nobody is asked before there is anything to tell.
    expect(phone.asked, ['start']);

    for (final role in ['customer', 'admin']) {
      server.requests.clear();
      Session.instance.user = _account(role);
      await messages.syncTokenWithBackend();
      await pumpEventQueue();
      expect(server.requests, [registered]);
    }
    expect(phone.asked, [
      'start',
      for (var account = 0; account < 2; account++) ...[
        'permission',
        'address',
      ],
    ]);
  });

  test('the phone is registered while the customer still thinks', () async {
    Session.instance.user = _account('customer');
    final answer = Completer<void>();
    phone.answer = answer.future;
    var answered = false;
    final sync =
        messages.syncTokenWithBackend().whenComplete(() => answered = true);
    await pumpEventQueue();
    expect(server.requests, [registered]);
    expect(answered, isFalse);
    answer.complete();
    await sync;
  });

  test('a partner gets no messages and is not asked', () async {
    Session.instance.user = _account('partner');
    await messages.syncTokenWithBackend();
    expect(server.requests, isEmpty);
    expect(phone.asked, isNot(contains('permission')));
  });

  test('a new address of the phone replaces the old one', () async {
    await messages.initialize();
    phone.replaceAddress('phone-2');
    await pumpEventQueue();
    expect(server.requests, isEmpty);
    Session.instance.user = _account('customer');
    phone.replaceAddress('phone-3');
    await pumpEventQueue();
    expect(server.requests, [registered.replaceFirst('phone-1', 'phone-3')]);
  });

  test('after signing out the phone gets nothing of the account', () async {
    Session.instance.user = _account('customer');
    await messages.initialize();
    await messages.syncTokenWithBackend();
    await pumpEventQueue();
    server.requests.clear();
    phone.tap({'id': '12', 'target_type': 'visa'});
    await pumpEventQueue();
    expect(messages.opened.value, isNotNull);

    await messages.detachTokenFromCurrentUser();
    expect(server.requests, ['DELETE /users/fcm-token {"token":"phone-1"}']);
    await messages.forgetPhone();
    expect(phone.asked.last, 'forget');
    expect(messages.opened.value, isNull);
  });

  // Android tells of the tap that starts the app in both ways.
  test('a tap that starts the app opens its page once', () async {
    phone.openedWith = {'id': '12', 'target_type': 'visa'};
    await messages.initialize();
    expect(messages.opened.value?.page, NotificationPage.visa);
    messages.opened.value = null;
    phone.tap({'id': '12', 'target_type': 'visa'});
    await pumpEventQueue();
    expect(messages.opened.value, isNull);
    phone.tap({'id': '13', 'target_type': 'passport'});
    await pumpEventQueue();
    expect(messages.opened.value?.page, NotificationPage.passport);
  });

  test('the next account does not get the address that is being forgotten',
      () async {
    Session.instance.user = _account('customer');
    await messages.syncTokenWithBackend();
    await pumpEventQueue();
    server.requests.clear();
    final forgotten = Completer<void>();
    phone.forgetting = forgotten.future;
    unawaited(messages.forgetPhone());
    await messages.syncTokenWithBackend();
    await pumpEventQueue();
    expect(server.requests, isEmpty);
    forgotten.complete();
    await pumpEventQueue();
    expect(server.requests,
        [registered.replaceFirst('phone-1', 'phone-after-sign-out')]);
  });

  testWidgets('a question without an answer does not stop the app',
      (tester) async {
    Session.instance.user = _account('customer');
    phone.answer = Completer<void>().future;
    var goesOn = false;
    unawaited(
        messages.syncTokenWithBackend().whenComplete(() => goesOn = true));
    await tester.pump(const Duration(seconds: 59));
    expect(goesOn, isFalse);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(goesOn, isTrue);
  });

  testWidgets('a phone without a connection does not keep the next account out',
      (tester) async {
    // Made here, so that it lives in the time of this test.
    messages = PushNotificationService(phone);
    Session.instance.user = _account('customer');
    unawaited(messages.syncTokenWithBackend());
    await tester.pump(const Duration(seconds: 1));
    expect(server.requests, [registered]);
    phone.forgetting = Completer<void>().future;
    unawaited(messages.forgetPhone());
    await tester.pump();
    phone.asked.clear();
    unawaited(messages.syncTokenWithBackend());
    await tester.pump(const Duration(seconds: 29));
    expect(phone.asked, isNot(contains('address')));
    await tester.pump(const Duration(seconds: 2));
    expect(phone.asked, contains('address'));
  });

  test('a build without Firebase stays quiet', () async {
    phone.isSetUp = false;
    Session.instance.user = _account('customer');
    await messages.initialize();
    await messages.syncTokenWithBackend();
    await messages.detachTokenFromCurrentUser();
    await messages.forgetPhone();
    expect(phone.asked, ['start']);
    expect(server.requests, isEmpty);
  });

  test('a message while the app is open is shown, and the bell knows it',
      () async {
    Session.instance.user = _account('customer');
    await messages.initialize();
    const news = PhoneMessage(title: 'News', body: 'Text', data: {'id': '12'});
    phone.receive(news);
    await pumpEventQueue();
    expect(phone.shown, [news]);
    expect(server.requests, ['GET /notifications']);
    // Once: the inbox of the server has it already.
    expect(NotificationsStore.instance.all.single.serverId, 12);
  });

  test('a tap says which page to open', () async {
    await messages.initialize();
    phone.tap({'id': '12', 'target_type': 'offer', 'offer_id': 'b'});
    await pumpEventQueue();
    final opened = messages.opened.value!;
    expect(opened.page, NotificationPage.offer);
    expect((opened.id, opened.offerId), ('server-12', 'b'));

    // What the administrators get only opens the app.
    messages.opened.value = null;
    phone.tap({});
    await pumpEventQueue();
    expect(messages.opened.value, isNull);
  });

  test('a tap that started the app is not lost', () async {
    phone.openedWith = {'id': '12', 'target_type': 'visa'};
    await messages.initialize();
    expect(messages.opened.value?.page, NotificationPage.visa);
  });
}
