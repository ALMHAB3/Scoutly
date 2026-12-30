import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/view_models/flexible_dates_view_model.dart';
import 'package:scoutly/models/flexible_flight_selection.dart';

void main() {
  FlexibleDatesViewModel open([FlexibleFlightSelection? initial]) =>
      FlexibleDatesViewModel(
          initial: initial, clock: () => DateTime(2026, 11, 20));

  final november = DateTime(2026, 11), december = DateTime(2026, 12);
  final january = DateTime(2027);

  test('offers three months and starts with a week in this one', () {
    final dates = open();
    expect(dates.months, [november, december, january]);
    expect(dates.selection!.departureMonths, [november]);
    expect(dates.selection!.tripDurationDays, 7);
    expect(dates.selection!.isCustomDuration, isFalse);
  });

  test('keeps what was chosen before, without the months that are over', () {
    final dates = open(FlexibleFlightSelection(
      departureMonths: [DateTime(2026, 10), DateTime(2027, 1, 9)],
      tripDurationDays: 12,
      isCustomDuration: true,
    ));
    expect(dates.selection!.departureMonths, [january]);
    expect(dates.isOther, isTrue);
    expect(dates.otherDays, '12');
    expect(dates.selection!.tripDurationDays, 12);
  });

  test('one month at least stays chosen, sorted', () {
    final dates = open()..toggle(november);
    expect(dates.selection!.departureMonths, [november]);
    dates
      ..toggle(january)
      ..toggle(december);
    expect(dates.selection!.departureMonths, [november, december, january]);
    dates.toggle(november);
    expect(dates.isSelected(november), isFalse);
    expect(dates.selection!.departureMonths, [december, january]);
  });

  test('two days are a weekend', () {
    final dates = open()..chooseDays(2);
    expect(dates.selection!.weekendsOnly, isTrue);
    dates.chooseDays(30);
    expect(dates.isChosen(30), isTrue);
    expect(dates.selection!.weekendsOnly, isFalse);
  });

  test('another length is typed, up to 60 days', () {
    final dates = open()..chooseOther();
    expect(dates.selection!.tripDurationDays, 10);
    expect(dates.selection!.isCustomDuration, isTrue);
    for (final wrong in ['', 'x', '0', '61']) {
      dates.typeDays(wrong);
      expect(dates.selection, isNull, reason: wrong);
    }
    dates.typeDays('2');
    expect(dates.selection!.tripDurationDays, 2);
    expect(dates.selection!.weekendsOnly, isFalse);
    dates.chooseDays(7);
    expect(dates.selection!.tripDurationDays, 7);
    dates.chooseOther();
    expect(dates.selection!.tripDurationDays, 2);
  });
}
