import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// A message that arrives on the phone. [data] names the page it is about, in
/// the words of the server's inbox.
class PhoneMessage {
  const PhoneMessage(
      {required this.title, required this.body, this.data = const {}});

  final String title;
  final String body;
  final Map<String, dynamic> data;
}

/// What the phone does for the messages of the server.
abstract interface class PhoneMessaging {
  /// Called once, before everything else. It fails where messages cannot
  /// arrive. [channelName] is what the phone's settings call the messages.
  Future<void> start({required String channelName});

  /// Asks the customer, unless the phone knows the answer. Android asks twice
  /// at most.
  Future<void> askPermission();

  /// Where the server finds this app on this phone.
  Future<String?> address();

  /// Makes the present address useless and takes away the messages that are
  /// still shown.
  Future<void> forgetAddress();

  Stream<String> get newAddresses;

  /// Messages that arrive while the app is open; the phone does not show them
  /// by itself.
  Stream<PhoneMessage> get arrivals;
  Future<void> show(PhoneMessage message);

  /// The data of messages that are tapped while the app runs.
  Stream<Map<String, dynamic>> get taps;

  /// The data of the message whose tap started the app.
  Future<Map<String, dynamic>?> tapThatOpenedTheApp();
}

/// Firebase Cloud Messaging on Android. The project comes from
/// android/app/google-services.json; see docs/PHONE_NOTIFICATIONS.md.
class FirebasePhoneMessaging implements PhoneMessaging {
  static const _channelId = 'scoutly_default';

  final _banners = FlutterLocalNotificationsPlugin();
  final _bannerTaps = StreamController<Map<String, dynamic>>.broadcast();
  late AndroidNotificationDetails _look;

  static FirebaseMessaging get _firebase => FirebaseMessaging.instance;

  @override
  Future<void> start({required String channelName}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw UnsupportedError('Messages are set up for Android only');
    }
    await Firebase.initializeApp();
    await _banners.initialize(
      const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification')),
      onDidReceiveNotificationResponse: (tap) {
        final data = _dataOf(tap.payload);
        if (data != null) _bannerTaps.add(data);
      },
    );
    await _banners
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(AndroidNotificationChannel(
            _channelId, channelName,
            importance: Importance.high));
    _look = AndroidNotificationDetails(_channelId, channelName,
        importance: Importance.high, priority: Priority.high);
  }

  @override
  Future<void> askPermission() => _firebase.requestPermission();

  @override
  Future<String?> address() => _firebase.getToken();

  @override
  Future<void> forgetAddress() async {
    await _banners.cancelAll();
    await _firebase.deleteToken();
  }

  @override
  Stream<String> get newAddresses => _firebase.onTokenRefresh;

  @override
  Stream<PhoneMessage> get arrivals =>
      FirebaseMessaging.onMessage.map((message) => PhoneMessage(
            title: message.notification?.title ?? '',
            body: message.notification?.body ?? '',
            data: message.data,
          ));

  @override
  Future<void> show(PhoneMessage message) => _banners.show(
      // A message has one banner; administrators have one for each kind of
      // request. Android takes 32 bits.
      (int.tryParse('${message.data['id']}') ?? message.body.hashCode) &
          0x7fffffff,
      message.title,
      message.body,
      NotificationDetails(android: _look),
      payload: jsonEncode(message.data));

  @override
  Stream<Map<String, dynamic>> get taps {
    final all = StreamController<Map<String, dynamic>>.broadcast();
    FirebaseMessaging.onMessageOpenedApp
        .listen((message) => all.add(message.data));
    _bannerTaps.stream.listen(all.add);
    return all.stream;
  }

  @override
  Future<Map<String, dynamic>?> tapThatOpenedTheApp() async {
    final message = await _firebase.getInitialMessage();
    if (message != null) return message.data;
    // A banner of the open app that was tapped after the app was closed.
    final launch = await _banners.getNotificationAppLaunchDetails();
    return launch?.didNotificationLaunchApp == true
        ? _dataOf(launch!.notificationResponse?.payload)
        : null;
  }

  static Map<String, dynamic>? _dataOf(String? payload) =>
      payload == null ? null : jsonDecode(payload) as Map<String, dynamic>;
}
