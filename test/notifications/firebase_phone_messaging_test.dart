import 'dart:io';

// The stand-in that comes with firebase_core.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/phone_messaging.dart';

/// What the app asks of the plugins, and what it makes of their answers.
void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const firebase = MethodChannel('plugins.flutter.io/firebase_messaging');
  const banners = MethodChannel('dexterous.com/flutter/local_notifications');
  const visa = {'id': '12', 'target_type': 'visa'};

  late List<MethodCall> calls;
  late Map<String, Object?> answers;
  late FirebasePhoneMessaging phone;

  MethodCall called(String method) =>
      calls.singleWhere((call) => call.method == method);

  Future<void> tell(MethodChannel plugin, String method, Object? arguments) =>
      messenger.handlePlatformMessage(plugin.name,
          plugin.codec.encodeMethodCall(MethodCall(method, arguments)), (_) {});

  setUp(() async {
    calls = [];
    answers = {
      'initialize': true,
      'Messaging#getToken': {'token': 'phone-1'}
    };
    setupFirebaseCoreMocks();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    for (final plugin in [firebase, banners]) {
      messenger.setMockMethodCallHandler(plugin, (call) async {
        calls.add(call);
        return answers[call.method];
      });
    }
    phone = FirebasePhoneMessaging();
  });

  test('the phone has the channel that the server and Android name', () async {
    await phone.start(channelName: 'News');
    final channel = called('createNotificationChannel').arguments as Map;
    expect((channel['id'], channel['name']), ('scoutly_default', 'News'));
    for (final file in [
      'backend/src/main/java/com/scoutly/api/FirebaseClient.java',
      'android/app/src/main/AndroidManifest.xml',
    ]) {
      expect(File(file).readAsStringSync(), contains('"scoutly_default"'));
    }
    expect(await phone.address(), 'phone-1');
  });

  test('a message of the open app becomes a banner that knows its page',
      () async {
    await phone.start(channelName: 'News');
    final arrived = phone.arrivals.first;
    expect(await phone.address(), isNotNull);
    await tell(firebase, 'Messaging#onMessage', {
      'notification': {'title': 'Visa', 'body': 'Approved'},
      'data': visa,
    });
    final message = await arrived;
    expect((message.title, message.body), ('Visa', 'Approved'));
    expect(message.data, visa);

    await phone.show(message);
    final banner = called('show').arguments as Map;
    expect((banner['id'], banner['title'], banner['body']),
        (12, 'Visa', 'Approved'));
    expect(
        (banner['platformSpecifics'] as Map)['channelId'], 'scoutly_default');

    final tapped = phone.taps.first;
    await tell(banners, 'didReceiveNotificationResponse', {
      'notificationId': 12,
      'notificationResponseType': 0,
      'payload': banner['payload'],
    });
    expect(await tapped, visa);
  });

  test('a message without a number has one banner for what it says', () async {
    await phone.start(channelName: 'News');
    for (var time = 0; time < 2; time++) {
      await phone.show(const PhoneMessage(title: 'Request', body: 'A visa'));
    }
    final numbers = {
      for (final call in calls.where((call) => call.method == 'show'))
        (call.arguments as Map)['id'] as int
    };
    expect(numbers.single, inInclusiveRange(0, 0x7fffffff));
  });

  test('a tap outside of the app is told', () async {
    await phone.start(channelName: 'News');
    final tapped = phone.taps.first;
    await phone.address();
    await tell(firebase, 'Messaging#onMessageOpenedApp', {'data': visa});
    expect(await tapped, visa);
  });

  test('the tap that started the app is known', () async {
    await phone.start(channelName: 'News');
    answers['getNotificationAppLaunchDetails'] = {
      'notificationLaunchedApp': false
    };
    expect(await phone.tapThatOpenedTheApp(), isNull);

    answers['getNotificationAppLaunchDetails'] = {
      'notificationLaunchedApp': true,
      'notificationResponse': {
        'notificationId': 12,
        'notificationResponseType': 0,
        'payload': '{"id":"12","target_type":"visa"}',
      },
    };
    expect(await phone.tapThatOpenedTheApp(), visa);

    answers['Messaging#getInitialMessage'] = {
      'data': {'id': '13', 'target_type': 'passport'}
    };
    expect(await phone.tapThatOpenedTheApp(),
        {'id': '13', 'target_type': 'passport'});
  });

  test('a forgotten phone shows nothing of the account any more', () async {
    await phone.start(channelName: 'News');
    calls.clear();
    await phone.forgetAddress();
    expect(calls.map((call) => call.method),
        ['cancelAll', 'Messaging#deleteToken']);
  });

  test('only Android is set up', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await expectLater(phone.start(channelName: 'News'), throwsUnsupportedError);
    expect(calls, isEmpty);
  });
}
