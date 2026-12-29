import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/models/offer_booking_request.dart';

void main() {
  test('parses request status, dates, and numeric prices from the API', () {
    final request = OfferBookingRequest.fromJson({
      'id': 12,
      'reference': 'OR-1234ABCD',
      'offer_id': 'tripoli-week',
      'offer_title': 'Tripoli week',
      'offer_title_ar': 'أسبوع طرابلس',
      'offer_location': 'طرابلس',
      'offer_image_url': 'https://example.invalid/tripoli.jpg',
      'estimated_price_usd': '1800.00',
      'preferred_travel_date': '2027-02-10',
      'travelers': 2,
      'customer_note': 'Family trip',
      'status': 'availability_confirmed',
      'confirmed_price_usd': 1950,
      'admin_note': 'Supplier checked',
      'created_at': '2026-12-27T12:00:00Z',
      'customer_name': 'Test Customer',
      'customer_email': 'test@example.invalid',
    });

    expect(request.id, '12');
    expect(request.reference, 'OR-1234ABCD');
    expect(request.estimatedPriceUsd, 1800);
    expect(request.confirmedPriceUsd, 1950);
    expect(request.preferredTravelDate, DateTime(2027, 2, 10));
    expect(request.travelers, 2);
    expect(request.status, 'availability_confirmed');
    expect(request.displayTitle('ar'), 'أسبوع طرابلس');
    expect(request.displayTitle('en'), 'Tripoli week');
    expect(request.customerName, 'Test Customer');
  });
}
