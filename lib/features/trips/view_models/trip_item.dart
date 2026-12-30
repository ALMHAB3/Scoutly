import '../../../core/constants/media_urls.dart';
import '../../../models/booking_model.dart';
import '../../../models/transfer_model.dart';
import '../../../models/trip_model.dart';

enum TripTab {
  upcoming,
  active,
  completed,
  cancelled;

  /// Cancelled and completed stay as stored; the dates decide the others.
  static TripTab of(String stored, DateTime start, DateTime end, DateTime now) {
    final status = stored.trim().toLowerCase();
    if (status == 'cancelled') return cancelled;
    if (status == 'completed') return completed;
    if (now.isBefore(start)) return upcoming;
    return now.isAfter(end) ? completed : active;
  }
}

enum TripKind {
  flight,
  hotel,
  car,
  tour,
  transfer;

  static TripKind ofBooking(BookingType type) => switch (type) {
        BookingType.hotel => hotel,
        BookingType.car => car,
        BookingType.attraction ||
        BookingType.package ||
        BookingType.visa =>
          tour,
      };
}

/// One entry of My Trips: a flight, a booking or a ride.
class TripItem {
  const TripItem({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.start,
    required this.end,
    required this.status,
    this.imageUrl,
    this.price,
    this.priceCurrencyCode = 'USD',
    this.isSimulated = false,
    this.reference,
    this.flight,
    this.booking,
    this.transfer,
  });

  factory TripItem.ofFlight(TripModel trip, DateTime now) {
    final start = trip.departureDate;
    final end = trip.returnDate?.add(const Duration(days: 1)) ??
        trip.arrivalDate ??
        start.add(const Duration(hours: 6));
    final paid = trip.bookingDisplayAmount;
    return TripItem(
      kind: TripKind.flight,
      title: '${trip.originCity} → ${trip.destinationCity}',
      subtitle: '${trip.originCode} → ${trip.destinationCode} · '
          '${trip.airline ?? trip.flightNumber}',
      start: start,
      end: end,
      status: TripTab.of(trip.status, start, end, now),
      imageUrl: _cityPicture(trip.destinationCode),
      price: paid ?? trip.price,
      priceCurrencyCode:
          paid == null ? trip.priceCurrencyCode : trip.bookingCurrencyCode,
      isSimulated: trip.isSimulated,
      reference: trip.bookingRef ?? trip.flightNumber,
      flight: trip,
    );
  }

  factory TripItem.ofBooking(BookingModel booking, DateTime now) {
    final end = booking.endDate ?? booking.date.add(const Duration(days: 1));
    return TripItem(
      kind: TripKind.ofBooking(booking.type),
      title: booking.title,
      subtitle: booking.subtitle,
      start: booking.date,
      end: end,
      status: TripTab.of(booking.status, booking.date, end, now),
      imageUrl: booking.imageUrl,
      price: booking.paidAmount,
      priceCurrencyCode: booking.paidCurrencyCode,
      reference: booking.refCode,
      booking: booking,
    );
  }

  /// Null as long as the ride has no pickup time.
  static TripItem? ofTransfer(TransferModel transfer, DateTime now) {
    final start = transfer.pickupTime;
    if (start == null) return null;
    final minutes =
        transfer.durationMinutes > 0 ? transfer.durationMinutes : 60;
    final end = start.add(Duration(minutes: minutes));
    return TripItem(
      kind: TripKind.transfer,
      title: '${transfer.pickupLocation} → ${transfer.dropoffLocation}',
      subtitle: '${transfer.providerName} · ${transfer.vehicleType}',
      start: start,
      end: end,
      status: TripTab.of(transfer.status, start, end, now),
      imageUrl: transfer.vehicleImageUrl,
      price: transfer.priceUSD,
      transfer: transfer,
    );
  }

  final TripKind kind;
  final String title;
  final String subtitle;
  final DateTime start;
  final DateTime end;
  final TripTab status;
  final String? imageUrl;
  final double? price;
  final String priceCurrencyCode;
  final bool isSimulated;
  final String? reference;
  final TripModel? flight;
  final BookingModel? booking;
  final TransferModel? transfer;

  /// Reviews are written once the trip is over.
  bool get canReview => status == TripTab.completed;

  /// Not over and not cancelled.
  bool get isOpen => status == TripTab.upcoming || status == TripTab.active;

  static String? _cityPicture(String airport) =>
      switch (airport.toUpperCase()) {
        'MJI' => MediaUrls.cityTripoli,
        'MRA' => MediaUrls.cityMisrata,
        'BEN' => MediaUrls.cityBenghazi,
        'CAI' => MediaUrls.cityCairo,
        'TUN' => MediaUrls.cityTunis,
        'IST' => MediaUrls.cityIstanbul,
        'JED' => MediaUrls.cityJeddah,
        'DXB' => MediaUrls.cityDubai,
        _ => null,
      };
}
