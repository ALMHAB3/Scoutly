import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/models/booking_model.dart';

void main() {
  test('a car booking keeps the currency it was paid in', () {
    final booking = BookingModel(
      id: '1',
      type: BookingType.car,
      title: 'BMW X5',
      subtitle: 'Tripoli',
      date: DateTime.utc(2026, 11, 24),
      price: 310,
      bookingCurrencyCode: 'LYD',
      bookingDisplayAmount: 1984,
    );
    final json = booking.toJson();
    expect(json['booking_currency'], 'LYD');
    expect(json['booking_display_amount'], 1984);
    final back = BookingModel.fromJson({...json, 'id': '1'});
    expect(back.paidAmount, 1984);
    expect(back.paidCurrencyCode, 'LYD');
    final legacy = BookingModel.fromJson({...json}
      ..remove('booking_currency')
      ..remove('booking_display_amount'));
    expect(legacy.paidAmount, 310);
    expect(legacy.paidCurrencyCode, 'USD');
  });
}
