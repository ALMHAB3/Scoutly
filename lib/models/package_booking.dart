import '../core/booking/charge.dart';
import 'flight_checkout_passenger.dart';
import 'travel_package_proposal.dart';

/// A flight of a package with its seats and the travelers who sit there.
typedef PackageFlightBooking = ({
  TravelPackageItem item,
  List<String> seats,
  List<FlightCheckoutPassenger> travelers,
});

/// Who asks for the visa.
typedef VisaApplicant = ({String name, String nationality});

/// A package that is paid and has to be booked.
class PackageBookingDraft {
  const PackageBookingDraft({
    required this.proposal,
    required this.flights,
    required this.charge,
    required this.language,
    this.visa,
    this.attemptId,
  });

  final TravelPackageProposal proposal;
  final List<PackageFlightBooking> flights;
  final Charge charge;
  final String language;
  final VisaApplicant? visa;

  /// The payment that covers the package.
  final int? attemptId;

  Map<String, dynamic> toJson() => {
        'package': proposal.toJson(),
        'flights': [
          for (final flight in flights)
            {
              'listing_id': flight.item.details['listing_id'],
              'seats': flight.seats,
              'passengers': [
                for (final traveler in flight.travelers) traveler.toJson(),
              ],
            },
        ],
        if (visa case (:final name, :final nationality))
          'visa': {'applicant_name': name, 'nationality': nationality},
        if (attemptId != null) 'payment_attempt_id': attemptId,
        'booking_currency': charge.currency,
        'booking_display_amount': charge.amount,
        'language': language,
      };
}

/// One service of a booked package.
class PackageBooking {
  const PackageBooking({
    required this.type,
    required this.reference,
    required this.summary,
    required this.isRequested,
    this.price,
    this.flight,
  });

  final String type;
  final String reference;
  final String summary;

  /// Null when the partner sets the price later.
  final double? price;

  /// Asked for, but not confirmed yet.
  final bool isRequested;

  /// The flight, for its tickets.
  final PackageFlightBooking? flight;
}

/// What a paid package was booked as.
class PackageReceipt {
  const PackageReceipt({
    required this.reference,
    required this.bookings,
    required this.paid,
  });

  /// From the [answer] of the server to [draft]. It lists the flights in the
  /// order of the package.
  factory PackageReceipt.of(
      PackageBookingDraft draft, Map<String, dynamic> answer) {
    final flights = draft.flights.iterator;
    final bookings = answer['bookings'];
    return PackageReceipt(
      reference: '${answer['reference'] ?? ''}',
      paid: draft.charge,
      bookings: [
        if (bookings is List)
          for (final booking in bookings.whereType<Map>())
            PackageBooking(
              type: '${booking['type']}',
              reference: '${booking['reference'] ?? ''}',
              summary: '${booking['summary'] ?? ''}',
              isRequested: booking['status'] == 'requested',
              price: double.tryParse('${booking['price']}'),
              flight: booking['type'] == 'flight' && flights.moveNext()
                  ? flights.current
                  : null,
            ),
      ],
    );
  }

  final String reference;
  final List<PackageBooking> bookings;

  /// One payment for the whole package.
  final Charge paid;
}
