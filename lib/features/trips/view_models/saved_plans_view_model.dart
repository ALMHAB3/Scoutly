import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../models/saved_plan.dart';
import '../data/saved_plans_store.dart';

/// The day plans kept on this device.
class SavedPlansViewModel extends ViewModel {
  SavedPlansViewModel({SavedPlansStore? store})
      : _store = store ?? SavedPlansStore.instance {
    follow(_store);
    unawaited(_store.load());
  }

  final SavedPlansStore _store;

  List<SavedPlan> get plans => _store.all;

  /// Reads the plans again after a pull.
  Future<bool> refresh() async {
    await _store.load();
    return true;
  }

  Future<void> remove(SavedPlan plan) => _store.remove(plan.id);
}
