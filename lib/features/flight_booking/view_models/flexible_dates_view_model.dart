import '../../../core/mvvm/view_model.dart';
import '../../../models/flexible_flight_selection.dart';

/// Chooses months to leave in and a length for the trip, instead of days.
class FlexibleDatesViewModel extends ViewModel {
  FlexibleDatesViewModel({
    FlexibleFlightSelection? initial,
    DateTime Function() clock = DateTime.now,
  }) {
    final now = clock();
    months = List.unmodifiable(
        [for (var i = 0; i < 3; i++) DateTime(now.year, now.month + i)]);
    if (initial == null) {
      _chosen = {months.first};
      return;
    }
    final before = {
      for (final month in initial.departureMonths)
        DateTime(month.year, month.month),
    };
    _chosen = before.intersection({...months});
    if (_chosen.isEmpty) _chosen = {months.first};
    _days = initial.tripDurationDays;
    _other = initial.isCustomDuration || !_usual.contains(_days);
    if (_other) _otherDays = '$_days';
  }

  static const _weekend = 2, _usual = {_weekend, 7, 30}, _longest = 60;

  /// The months to choose from, this one first.
  late final List<DateTime> months;
  late Set<DateTime> _chosen;
  int _days = 7;

  /// Whether the customer types the length.
  bool get isOther => _other;
  bool _other = false;

  /// The length as it is typed.
  String get otherDays => _otherDays;
  String _otherDays = '10';

  bool isSelected(DateTime month) => _chosen.contains(month);

  /// Whether [days] is the length, chosen and not typed.
  bool isChosen(int days) => !_other && _days == days;

  bool get isWeekend => isChosen(_weekend);

  /// Null while the typed length is not between 1 and 60 days.
  FlexibleFlightSelection? get selection {
    final days = _other ? int.tryParse(_otherDays) : _days;
    if (days == null || days < 1 || days > _longest) return null;
    return FlexibleFlightSelection(
      departureMonths: [..._chosen]..sort(),
      tripDurationDays: days,
      weekendsOnly: isWeekend,
      isCustomDuration: _other,
    );
  }

  /// One month at least stays chosen.
  void toggle(DateTime month) {
    if (!_chosen.contains(month)) {
      _chosen.add(month);
    } else if (_chosen.length > 1) {
      _chosen.remove(month);
    }
    notifyListeners();
  }

  void chooseDays(int days) {
    _days = days;
    _other = false;
    notifyListeners();
  }

  void chooseOther() {
    _other = true;
    notifyListeners();
  }

  void typeDays(String days) {
    _otherDays = days;
    notifyListeners();
  }
}
