import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../models/flight_booking_model.dart';
import '../data/flight_booking_repository.dart';

/// Confirms a paid flight and shows its tickets.
class FlightConfirmationViewModel extends ViewModel {
  FlightConfirmationViewModel(this.draft,
      {FlightBookingRepository bookings = const FlightBookingRepository()})
      : _bookings = bookings;

  /// What was paid.
  final FlightBookingDraft draft;
  final FlightBookingRepository _bookings;

  FlightBookingConfirmation? _confirmation;
  bool _confirming = false;

  bool get isLoading => _confirmation == null && !_failed;

  bool get hasFailed => _failed;
  bool _failed = false;

  /// What the server says about the failure.
  String? get error => _error;
  String? _error;

  String get reference => _confirmation?.reference ?? '';

  List<String> get seats => _known(_confirmation?.seats) ?? draft.seats;
  List<String> get extras => _known(_confirmation?.extras) ?? draft.extras;

  static List<String>? _known(List<String>? values) =>
      values == null || values.isEmpty ? null : values;

  /// The name for a ticket without one.
  String? get customerName => switch (_bookings.user?.name) {
        final name? when name.trim().isNotEmpty => name,
        _ => null,
      };

  /// Books the flight; [title] and [subtitle] are those of the notification.
  Future<void> confirm(
      {required String title, required String subtitle}) async {
    if (_confirming || _confirmation != null) return;
    _confirming = true;
    _failed = false;
    _error = null;
    notifyListeners();
    try {
      final answer = await _bookings.confirm(draft);
      _confirmation = answer.data;
      _error = answer.errorMessage;
    } catch (error, stackTrace) {
      debugPrint('Flight booking confirmation failed: $error\n$stackTrace');
    }
    _confirming = false;
    _failed = _confirmation == null;
    notifyListeners();
    if (!_failed) {
      _bookings.announce(
          title: title, subtitle: subtitle, reference: reference);
    }
  }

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
