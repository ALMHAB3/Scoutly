import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/favorites/view_models/favorites_view_model.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/features/notifications/view_models/notifications_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/services/user_settings_sync.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/price_alerts/data/price_alerts_store.dart';
import 'package:scoutly/global_widgets/locale_controller.dart';
import 'package:scoutly/models/favorite_place.dart';
import 'package:scoutly/models/user_model.dart';

/// Minimal in-memory stand-in for the saved-data endpoints.
class _FakeServer implements HttpClientAdapter {
  final favorites = <Map<String, dynamic>>[];
  final alerts = <Map<String, dynamic>>[];
  Map<String, dynamic> settings = {};
  final calls = <String>[];
  int _nextAlertId = 100;
  bool refuseWrites = false;
  bool isDown = false;
  final notifications = <Map<String, dynamic>>[];

  /// Runs while a request is on its way.
  Future<void> Function()? meanwhile;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final body = options.data is Map
        ? Map<String, dynamic>.from(options.data as Map)
        : <String, dynamic>{};
    final path = options.uri.path.replaceFirst(RegExp(r'^.*/api'), '');
    calls.add('${options.method} $path');
    Object? reply;
    if (meanwhile case final happening? when options.method == 'GET') {
      meanwhile = null;
      await happening();
    }
    if (isDown || refuseWrites && options.method != 'GET') {
      return ResponseBody.fromString('{}', 503, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType]
      });
    }
    switch ('${options.method} $path') {
      case 'GET /favorites':
        reply = {'favorites': favorites};
      case 'POST /favorites':
        favorites.removeWhere((f) => f['id'] == body['id']);
        favorites.insert(0, body);
        reply = {'favorite': body};
      case 'DELETE /favorites':
        favorites
            .removeWhere((f) => f['id'] == options.uri.queryParameters['id']);
        return ResponseBody.fromString('', 204);
      case 'GET /notifications':
        reply = {'notifications': notifications};
      case 'GET /price-alerts':
        reply = {'price_alerts': alerts};
      case 'POST /price-alerts':
        final alert = {
          ...body,
          'id': _nextAlertId++,
          'created_at': '2035-01-01T00:00:00Z',
        };
        alerts.insert(0, alert);
        reply = {'price_alert': alert};
      case 'GET /settings':
        reply = {'settings': settings};
      case 'PUT /settings':
        settings = {...settings, ...body};
        reply = {'settings': settings};
      default:
        if (options.method == 'DELETE' && path.startsWith('/price-alerts/')) {
          final id = int.parse(path.split('/').last);
          alerts.removeWhere((a) => a['id'] == id);
          return ResponseBody.fromString('', 204);
        }
        return ResponseBody.fromString('{"message":"not found"}', 404,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType]
            });
    }
    return ResponseBody.fromString(jsonEncode(reply), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _FakeServer server;

  setUp(() {
    server = _FakeServer();
    ApiClient.instance.httpClientAdapterForTesting = server;
    Session.instance.user = const UserModel(
        id: 7, name: 'Sync user', email: 'sync@example.com', phone: '');
  });

  tearDown(() {
    Session.instance.user = null;
    FavoritesStore.instance.clear();
    NotificationsStore.instance.clear();
    PriceAlertsStore.instance.clear();
  });

  test('device favorites are uploaded once, then the server list is used',
      () async {
    const local = FavoritePlace(
        id: 'hotel:1',
        title: 'Old device hotel',
        subtitle: 'Tripoli',
        type: 'hotel');
    SharedPreferences.setMockInitialValues({
      'favorites_v2_sync@example.com': [jsonEncode(local.toJson())],
    });
    server.favorites.add({
      'id': 'attraction:2',
      'title': 'Saved on phone B',
      'subtitle': '',
      'type': 'attraction',
    });

    await FavoritesStore.instance.load();

    final ids = FavoritesStore.instance.all.map((f) => f.id).toSet();
    expect(ids, {'hotel:1', 'attraction:2'});
    expect(server.favorites.map((f) => f['id']), contains('hotel:1'));

    // Removed on another device: the next load follows the server.
    server.favorites.removeWhere((f) => f['id'] == 'hotel:1');
    await FavoritesStore.instance.load();
    expect(FavoritesStore.instance.all.map((f) => f.id), ['attraction:2']);
  });

  test('toggling a favorite saves and deletes it on the server', () async {
    SharedPreferences.setMockInitialValues({});
    await FavoritesStore.instance.load();
    const place = FavoritePlace(
        id: 'cafe:9', title: 'Cafe', subtitle: 'Old city', type: 'cafe');

    await FavoritesStore.instance.toggle(place);
    expect(server.favorites.single['id'], 'cafe:9');

    await FavoritesStore.instance.toggle(place);
    expect(server.favorites, isEmpty);
  });

  test('changes the server refused are kept and sent again', () async {
    SharedPreferences.setMockInitialValues({
      'favorites_v2_sync@example.com': ['not json'],
    });
    server.favorites.add(
        {'id': 'hotel:1', 'title': 'Hotel', 'subtitle': '', 'type': 'hotel'});
    final store = FavoritesStore.instance;
    await store.load();
    const cafe = FavoritePlace(
        id: 'cafe:9', title: 'Cafe', subtitle: 'Old city', type: 'cafe');

    server.refuseWrites = true;
    await store.toggle(cafe);
    await store.remove('hotel:1');
    await store.load();
    expect(store.all.map((f) => f.id), ['cafe:9']);

    server.refuseWrites = false;
    await store.load();
    expect(store.all.map((f) => f.id), ['cafe:9']);
    expect(server.favorites.map((f) => f['id']), ['cafe:9']);

    // Sent: a removal on another device now counts.
    server.favorites.clear();
    await store.load();
    expect(store.all, isEmpty);
  });

  test('price alerts use the server id and are removed on the server',
      () async {
    SharedPreferences.setMockInitialValues({});
    await PriceAlertsStore.instance.load();

    await PriceAlertsStore.instance.track(
      originCode: 'TIP',
      destinationCode: 'IST',
      departureDate: DateTime(2035, 12, 1),
      priceUsd: 250,
    );
    expect(server.alerts.single['departure_date'], '2035-12-01');
    expect(PriceAlertsStore.instance.all.single.id, '100');

    await PriceAlertsStore.instance.remove('100');
    expect(server.alerts, isEmpty);
    expect(server.calls, contains('DELETE /price-alerts/100'));
  });

  test('guests never call the saved-data endpoints', () async {
    Session.instance.user = null;
    SharedPreferences.setMockInitialValues({});
    await FavoritesStore.instance.load();
    await FavoritesStore.instance.toggle(
        const FavoritePlace(id: 'x', title: 'X', subtitle: '', type: 'hotel'));
    await UserSettingsSync.instance.push({'locale': 'ar'});
    expect(server.calls, isEmpty);
  });

  test('the language chosen before signing in wins over that of the account',
      () async {
    SharedPreferences.setMockInitialValues({});
    final account = Session.instance.user;
    final locale = LocaleController.instance;
    Session.instance.user = null;
    await locale.setLocale(const Locale('en'));
    expect(server.calls, isEmpty);

    server.settings = {'locale': 'ar'};
    Session.instance.user = account;
    await UserSettingsSync.instance.pullAndApply();
    expect(locale.locale.languageCode, 'en');
    expect(server.settings['locale'], 'en');

    // Changed on another phone afterwards: now the account counts.
    server.settings = {'locale': 'ar'};
    await UserSettingsSync.instance.pullAndApply();
    expect(locale.locale.languageCode, 'ar');
    expect(server.settings['locale'], 'ar');
  });

  test('settings changes are pushed and server settings are applied', () async {
    SharedPreferences.setMockInitialValues({});
    await UserSettingsSync.instance.push({'notif_promo': false});
    expect(server.settings['notif_promo'], false);

    server.settings = {'notif_trip': false, 'notif_general': true};
    await UserSettingsSync.instance.pullAndApply();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notif_trip'), false);
    expect(prefs.getBool('notif_general'), true);
  });

  group('a pull', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    Map<String, dynamic> hotel(String id) =>
        {'id': id, 'title': 'Hotel', 'subtitle': '', 'type': 'hotel'};

    test('shows what was saved on another device', () async {
      final favorites = FavoritesViewModel();
      addTearDown(favorites.dispose);
      server.favorites.add(hotel('1'));
      await FavoritesStore.instance.load();
      server.favorites.add(hotel('2'));
      final shown = <int>[];
      favorites.addListener(() => shown.add(favorites.places.length));
      expect(await favorites.refresh(), isTrue);
      expect(shown, [2]);
      server.isDown = true;
      expect(await favorites.refresh(), isFalse);
      expect(favorites.places, hasLength(2));
    });

    test('does not bring back a place that is removed meanwhile', () async {
      final favorites = FavoritesViewModel();
      addTearDown(favorites.dispose);
      server.favorites.add(hotel('1'));
      await FavoritesStore.instance.load();
      final list = [...server.favorites];
      server.meanwhile = () async {
        await favorites.remove(favorites.places.single);
        // The answer was made before the removal.
        server.favorites.addAll(list);
      };
      expect(await favorites.refresh(), isTrue);
      expect(favorites.places, isEmpty);
    });

    test('shows new notifications and keeps the old ones without an answer',
        () async {
      final page = NotificationsViewModel();
      addTearDown(page.dispose);
      Map<String, dynamic> row(int id) => {
            'id': id,
            'kind': 'booking',
            'title_en': 'Booked',
            'created_at': '2026-11-07T10:00:00Z',
            'is_read': false,
          };
      server.notifications.add(row(1));
      await page.load();
      server.notifications.add(row(2));
      final shown = <int>[];
      page.addListener(() => shown.add(page.unreadCount));
      expect(await page.refresh(), isTrue);
      expect(shown, [2]);
      server.isDown = true;
      expect(await page.refresh(), isFalse);
      expect(page.unreadCount, 2);
    });

    test('asks nothing for a guest', () async {
      Session.instance.user = null;
      expect(await FavoritesStore.instance.refresh(), isTrue);
      expect(await NotificationsStore.instance.refresh(), isTrue);
      expect(server.calls, isEmpty);
    });
  });
}
