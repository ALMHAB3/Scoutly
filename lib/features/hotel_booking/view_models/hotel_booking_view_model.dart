import '../../../core/booking/booking_desk.dart';
import '../../../core/booking/charge.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/currency_service.dart';
import '../../../models/booking_model.dart';
import '../../../models/hotel_model.dart';
import '../../../models/hotel_search.dart';

/// Booking a stay in [hotel]: the price and the payment.
class HotelBookingViewModel extends ViewModel {
  HotelBookingViewModel(this.hotel, this.params,
      {BookingDesk desk = const BookingDesk()})
      : _desk = desk {
    follow(CurrencyService.instance);
  }

  final HotelModel hotel;
  final HotelSearchParams params;
  final BookingDesk _desk;

  bool get isBooking => _booking;
  bool _booking = false;

  /// In the currency of the hotel.
  HotelPriceBreakdown get price =>
      hotel.pricingFor(params.nights, rooms: params.rooms);

  /// What the customer pays, in their own currency when there is a rate.
  Charge get charge =>
      customerCharge(price.totalPrice, from: hotel.priceCurrencyCode);

  /// Pays for the stay and books it. Null while it is being booked, and once
  /// it is booked.
  Future<BookingResult?> book({
    required Checkout checkout,
    required String confirmedTitle,
    BookingSaver? saving,
  }) async {
    if (_booking) return null;
    if (isHotelSoldOut(hotel, params.rooms)) {
      return (
        outcome: BookingOutcome.soldOut,
        reference: '',
        error: null,
        attemptId: null,
      );
    }
    _booking = true;
    notifyListeners();
    var booked = false;
    try {
      final charge = this.charge;
      final result = await _desk.book(
        BookingModel(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          type: BookingType.hotel,
          title: hotel.name,
          subtitle: hotel.address.isEmpty ? hotel.city : hotel.address,
          date: params.checkIn,
          endDate: params.checkOut,
          price: price.totalPrice,
          refCode: newBookingReference('H'),
          status: 'upcoming',
          imageUrl: hotel.imageUrl,
          partnerListingId: hotel.partnerListingId,
          rooms: params.rooms,
          bookingCurrencyCode: charge.currency,
          bookingDisplayAmount: charge.amount,
        ),
        charge: charge,
        checkout: checkout,
        confirmedTitle: confirmedTitle,
        saving: saving,
      );
      booked = result.outcome == BookingOutcome.booked;
      return result;
    } finally {
      _booking = booked;
      notifyListeners();
    }
  }
}
