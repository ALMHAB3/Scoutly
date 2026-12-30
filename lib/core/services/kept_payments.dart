/// Payments that have not turned into a booking yet.
///
/// When a booking fails after the customer paid, or the server could not be
/// asked whether they paid, the next attempt at the same purchase must use
/// that payment instead of charging again.
class KeptPayments {
  KeptPayments._();
  static final KeptPayments instance = KeptPayments._();

  final Map<String, int> _paid = {};
  final Map<String, String> _openSessions = {};
  final Set<String> _confirming = {};

  /// The last payment check got no answer, so it is not known whether the
  /// customer paid.
  bool outcomeUnknown = false;

  static String keyFor({
    required String? account,
    required String description,
    required double amount,
    required String currency,
  }) =>
      '${account ?? 'guest'}|$description|${currency.toUpperCase()}|$amount';

  int? paidAttempt(String key) => _paid[key];

  /// A payment page that was opened but not confirmed as paid.
  String? openSession(String key) => _openSessions[key];

  void opened(String key, String sessionId) => _openSessions[key] = sessionId;

  void closed(String key) {
    _openSessions.remove(key);
    _confirming.remove(key);
  }

  /// The customer finished paying, but the server cannot confirm it yet. The
  /// same purchase must not be charged again until it can.
  void confirming(String key) => _confirming.add(key);

  bool isConfirming(String key) => _confirming.contains(key);

  void paid(String key, int attemptId) {
    closed(key);
    _paid[key] = attemptId;
  }

  bool holds(int? attemptId) => _paid.containsValue(attemptId);

  /// The payment now belongs to a booking.
  void used(int? attemptId) =>
      _paid.removeWhere((_, attempt) => attempt == attemptId);

  void clear() {
    _paid.clear();
    _openSessions.clear();
    _confirming.clear();
    outcomeUnknown = false;
  }
}
