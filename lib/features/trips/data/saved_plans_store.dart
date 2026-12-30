import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/api/session.dart';
import '../../../core/services/secure_local_store.dart';
import '../../../models/itinerary_plan.dart';
import '../../../models/saved_plan.dart';

/// The day plans the customer kept. They stay on this device, also after
/// signing out, and each account sees only its own.
class SavedPlansStore extends ChangeNotifier {
  SavedPlansStore();

  static final instance = SavedPlansStore();

  static String get _key =>
      'saved_plans_v1_${Session.instance.user?.email ?? 'guest'}';

  List<SavedPlan> _plans = const [];
  String? _readKey;

  /// The change being made now, if any.
  Future<void>? _running;

  /// The newest first; empty until [load] has read those of this account.
  List<SavedPlan> get all => _readKey == _key ? _plans : const [];

  Future<void> load() => _change((plans) => plans, write: false);

  /// Returns the id under which the plan is kept.
  Future<String> save(ItineraryPlan plan) async {
    final id = '${DateTime.now().microsecondsSinceEpoch}';
    await _change((plans) => [SavedPlan(id: id, plan: plan), ...plans]);
    return id;
  }

  Future<void> remove(String id) =>
      _change((plans) => plans.where((plan) => plan.id != id).toList());

  /// One change at a time, so that none overwrites another.
  Future<void> _change(List<SavedPlan> Function(List<SavedPlan> plans) change,
      {bool write = true}) async {
    while (_running != null) {
      await _running;
    }
    final done = Completer<void>();
    _running = done.future;
    try {
      final key = _key;
      final plans = change([
        for (final text in await SecureLocalStore.instance.readList(key))
          if (_parse(text) case final plan?) plan,
      ]);
      if (write) {
        await SecureLocalStore.instance.writeList(
            key, [for (final plan in plans) jsonEncode(plan.toJson())]);
      }
      _plans = plans;
      _readKey = key;
    } finally {
      _running = null;
      done.complete();
    }
    notifyListeners();
  }

  /// Null for a plan that cannot be read, which must not hide the others.
  static SavedPlan? _parse(String text) {
    try {
      return SavedPlan.tryParse(jsonDecode(text));
    } on FormatException {
      return null;
    }
  }
}
