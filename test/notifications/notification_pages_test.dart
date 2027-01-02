import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/home/view_models/offers_view_model.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/features/notifications/view_models/notifications_view_model.dart';
import 'package:scoutly/features/notifications/views/notifications_screen.dart';
import 'package:scoutly/features/requests/views/my_trip_requests_screen.dart';
import 'package:scoutly/features/requests/views/passport_screen.dart';
import 'package:scoutly/global_widgets/app_shell.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/travel_package_model.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:scoutly/routes/app_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../home/fakes.dart';

/// An inbox with one notification; every other list is empty.
class _Inbox implements HttpClientAdapter {
  String row = '';

  /// How long the server takes to mark it as read.
  Duration slow = Duration.zero;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.method == 'PUT') {
      await Future<void>.delayed(slow);
      return ResponseBody.fromString('', 204);
    }
    final isInbox = options.uri.path.endsWith('/notifications');
    return ResponseBody.fromString(
        isInbox ? '{"notifications":[$row]}' : '{"requests":[]}', 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Inbox inbox;
  late FakeHomeRepository home;
  final opened = <RouteSettings>[];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    inbox = _Inbox();
    ApiClient.instance.httpClientAdapterForTesting = inbox;
    Session.instance.user = const UserModel(
        id: 7, name: 'Customer', email: 'pages@example.com', phone: '');
    NotificationsStore.instance.clear();
    home = FakeHomeRepository()
      ..storedOffers = ApiResult.success([offer('a'), offer('b')]);
    opened.clear();
  });
  tearDown(() {
    Session.instance.user = null;
    NotificationsStore.instance.clear();
    AppShellTabController.pendingIndex.value = null;
  });

  /// Taps the only notification, which is about [target].
  Future<void> tap(WidgetTester tester, String? target, {String? offer}) async {
    String text(String? value) => value == null ? 'null' : '"$value"';
    inbox.row = '{"id": 1, "kind": "booking", "title_en": "News",'
        ' "body_en": "Text", "created_at": "2027-01-02T10:00:00Z",'
        ' "is_read": false, "target_type": ${text(target)},'
        ' "offer_id": ${text(offer)}}';
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      onGenerateRoute: (settings) {
        opened.add(settings);
        return MaterialPageRoute(
            settings: settings,
            builder: (_) => Text('page ${settings.name}'));
      },
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => NotificationsScreen(
                  create: () => NotificationsViewModel(home: home)))),
          child: const Text('home'),
        ),
      ),
    ));
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('News'));
    await tester.pumpAndSettle();
  }

  testWidgets('a decision about a visa opens the visa page', (tester) async {
    await tap(tester, 'visa');
    expect(opened.single.name, AppRoutes.visa);
    expect(NotificationsStore.instance.hasUnread, isFalse);
  });

  testWidgets('one about a trip request opens the requests', (tester) async {
    await tap(tester, 'trip_request');
    expect(find.byType(MyTripRequestsScreen), findsOneWidget);
  });

  testWidgets('one about the passport opens the passport', (tester) async {
    await tap(tester, 'passport');
    expect(find.byType(PassportScreen), findsOneWidget);
  });

  testWidgets('a new offer opens it', (tester) async {
    await tap(tester, 'offer', offer: 'b');
    expect(opened.single.name, AppRoutes.packageDetail);
    expect((opened.single.arguments as TravelPackage).id, 'b');
  });

  testWidgets('an offer that is gone opens the others', (tester) async {
    await tap(tester, 'offer', offer: 'gone');
    expect(opened.single.name, AppRoutes.packagesList);
    expect((opened.single.arguments as PackagesListArgs).kind,
        PackagesListKind.deals);
  });

  testWidgets('one about a booking goes back to the trips', (tester) async {
    await tap(tester, 'booking');
    expect(find.text('home'), findsOneWidget);
    expect(AppShellTabController.pendingIndex.value, 3);
  });

  testWidgets('one about nothing else is only marked as read', (tester) async {
    await tap(tester, null);
    expect(opened, isEmpty);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(NotificationsStore.instance.hasUnread, isFalse);
  });

  testWidgets('the page does not wait for the server', (tester) async {
    inbox.slow = const Duration(seconds: 30);
    await tap(tester, 'visa');
    expect(opened.single.name, AppRoutes.visa);
    await tester.pump(const Duration(seconds: 31));
  });
}
