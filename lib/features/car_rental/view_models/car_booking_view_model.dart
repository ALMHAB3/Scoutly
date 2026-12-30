import '../../../core/booking/booking_desk.dart';
import '../../../core/booking/charge.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/currency_service.dart';
import '../../../models/booking_model.dart';
import '../../../models/car_model.dart';
import '../../../models/car_search.dart';

/// Renting [car]: the dates, the price and the payment.
class CarBookingViewModel extends ViewModel {
  CarBookingViewModel(this.car, CarSearchParams params,
      {BookingDesk desk = const BookingDesk()})
      : _params = params,
        _desk = desk {
    follow(CurrencyService.instance);
  }

  final CarModel car;
  final BookingDesk _desk;

  CarSearchParams get params => _params;
  CarSearchParams _params;

  bool get isBooking => _booking;
  bool _booking = false;

  String get name => '${car.brand} ${car.model}'.trim();

  CarRentalPriceBreakdown get price => car.pricingForDays(_params.days);

  /// What the customer pays, in their own currency when there is a rate.
  Charge get charge => customerCharge(price.totalPrice);

  String get pickupPlace =>
      car.pickupPlace.trim().isNotEmpty ? car.pickupPlace : _params.city;

  void setPickup(DateTime pickup) {
    _params = _params.withPickup(pickup);
    notifyListeners();
  }

  /// False when [back] is not after the pickup; the old date stays.
  bool setReturn(DateTime back) {
    final params = _params.withReturn(back);
    if (params == null) return false;
    _params = params;
    notifyListeners();
    return true;
  }

  /// Pays for the car and books it. Null while it is being booked, and once
  /// it is booked.
  Future<BookingResult?> book({
    required Checkout checkout,
    required String confirmedTitle,
    BookingSaver? saving,
  }) async {
    if (_booking) return null;
    if (car.availableVehicles < 1) {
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
          type: BookingType.car,
          title: name,
          subtitle: pickupPlace,
          date: _params.pickupDate,
          endDate: _params.returnDate,
          price: price.totalPrice,
          refCode: newBookingReference('C'),
          status: 'upcoming',
          imageUrl: car.imageUrl,
          partnerListingId: car.partnerListingId,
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
