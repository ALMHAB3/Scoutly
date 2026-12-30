import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';

/// Turns the tickets of a booked flight into a file, one at a time.
mixin TicketSaving on ViewModel {
  bool get isSaving => _saving;
  bool _saving = false;

  /// Runs [make], which turns the tickets into a file. False when it fails.
  Future<bool> saveTickets(Future<void> Function() make) async {
    if (_saving) return true;
    _saving = true;
    notifyListeners();
    try {
      await make();
      return true;
    } catch (error) {
      debugPrint('Tickets could not be saved: $error');
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }
}
