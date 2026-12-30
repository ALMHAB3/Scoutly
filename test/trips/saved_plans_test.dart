import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/api/session.dart';
import 'package:scoutly/core/services/secure_local_store.dart';
import 'package:scoutly/features/trips/data/saved_plans_store.dart';
import 'package:scoutly/models/itinerary_plan.dart';
import 'package:scoutly/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserModel _account(String email) =>
    UserModel.fromJson({'id': 1, 'name': 'A', 'email': email});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final plan = ItineraryPlan.tryParse(
      jsonDecode(File('test/fixtures/itinerary_plan.json').readAsStringSync())
          as Map<String, dynamic>)!;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    Session.instance.user = null;
  });
  tearDown(() => Session.instance.user = null);

  test('a kept plan is the same after the app starts again', () async {
    await SavedPlansStore().save(plan);
    final store = SavedPlansStore();
    await store.load();
    expect(store.all.single.plan.toJson(), plan.toJson());
    expect(store.all.single.plan.stopCount, plan.stopCount);
  });

  test('saving twice at once keeps both, the newest first', () async {
    final store = SavedPlansStore();
    final ids = await Future.wait([store.save(plan), store.save(plan)]);
    expect([for (final saved in store.all) saved.id], ids.reversed);
    await store.remove(ids.first);
    expect(store.all.single.id, ids.last);
  });

  test('each account sees only its own plans, also after signing out',
      () async {
    final store = SavedPlansStore();
    Session.instance.user = _account('a@example.com');
    await store.save(plan);
    Session.instance.user = _account('b@example.com');
    expect(store.all, isEmpty);
    await store.load();
    expect(store.all, isEmpty);
    Session.instance.user = _account('a@example.com');
    await Session.instance.end();
    Session.instance.user = _account('a@example.com');
    await store.load();
    expect(store.all, hasLength(1));
  });

  test('a plan that cannot be read does not hide the others', () async {
    final store = SavedPlansStore();
    await store.save(plan);
    const key = 'saved_plans_v1_guest';
    final texts = await SecureLocalStore.instance.readList(key);
    await SecureLocalStore.instance
        .writeList(key, ['not json', '{"id":"1"}', ...texts]);
    await store.load();
    expect(store.all, hasLength(1));
  });
}
