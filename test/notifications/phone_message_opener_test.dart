import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/push_notification_service.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/features/notifications/view_models/notifications_view_model.dart';
import 'package:scoutly/features/notifications/views/phone_message_opener.dart';
import 'package:scoutly/global_widgets/app_shell.dart';
import 'package:scoutly/models/notification_item.dart';
import 'package:scoutly/models/travel_package_model.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:scoutly/routes/app_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../home/fakes.dart';

class _Server implements HttpClientAdapter {
  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add('${options.method} ${options.uri.path.split('/api').last}');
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

void main() {
  late _Server server;
  final opened = <RouteSettings>[];
  final tapped = PushNotificationService.instance.opened;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    ApiClient.instance.httpClientAdapterForTesting = server;
    Session.instance.user = const UserModel(
        id: 7, name: 'Customer', email: 'tap@example.com', phone: '');
    NotificationsStore.instance.clear();
    opened.clear();
  });
  tearDown(() {
    tapped.value = null;
    Session.instance.user = null;
    NotificationsStore.instance.clear();
    AppShellTabController.pendingIndex.value = null;
  });

  NotificationItem about(String target, {String? offer}) =>
      NotificationItem.fromServerJson(
          {'id': '12', 'target_type': target, 'offer_id': offer});

  Future<void> pumpHome(WidgetTester tester) async {
    final home = FakeHomeRepository()
      ..storedOffers = ApiResult.success([offer('a'), offer('b')]);
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: (settings) {
        opened.add(settings);
        return MaterialPageRoute(
            settings: settings, builder: (_) => Text('page ${settings.name}'));
      },
      home: PhoneMessageOpener(
        create: () => NotificationsViewModel(home: home),
        child: const Text('home'),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a tap opens the page, and the bell counts it as read',
      (tester) async {
    await pumpHome(tester);
    expect(opened, isEmpty);
    tapped.value = about('visa');
    await tester.pumpAndSettle();
    expect(opened.single.name, AppRoutes.visa);
    expect(tapped.value, isNull);
    expect(
        server.requests, ['GET /notifications', 'PUT /notifications/12/read']);
    expect(NotificationsStore.instance.hasUnread, isFalse);

    // Another one, while that page is open.
    tapped.value = about('offer', offer: 'b');
    await tester.pumpAndSettle();
    expect(opened.last.name, AppRoutes.packageDetail);
    expect((opened.last.arguments as TravelPackage).id, 'b');
  });

  testWidgets('a tap that started the app opens it once home is there',
      (tester) async {
    tapped.value = about('visa');
    await pumpHome(tester);
    expect(opened.single.name, AppRoutes.visa);
  });

  testWidgets('one about a booking goes back to the trips', (tester) async {
    await pumpHome(tester);
    tapped.value = about('visa');
    await tester.pumpAndSettle();
    tapped.value = about('booking');
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(AppShellTabController.pendingIndex.value, 3);
  });
}
