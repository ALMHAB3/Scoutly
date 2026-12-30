import 'dart:async';

import '../../../core/booking/booking_desk.dart';
import '../../../core/booking/charge.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/currency_service.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../models/flight_checkout_passenger.dart';
import '../../../models/flight_seat_map.dart';
import '../../../models/package_booking.dart';
import '../../../models/travel_package_proposal.dart';
import '../../../models/user_model.dart';
import '../../flight_booking/data/flight_booking_repository.dart';
import '../data/package_repository.dart';

/// The seats of one flight of the package.
class PackageFlight {
  PackageFlight(this.item);

  final TravelPackageItem item;
  String get id => item.listingId;

  /// Null until it is read.
  FlightSeatMap? get map => _map;
  FlightSeatMap? _map;

  bool get hasFailed => _failed;
  bool _failed = false;

  Set<String> get seats => _seats;
  final _seats = <String>{};

  bool get isComplete => _seats.length == item.passengers;
}

/// The dates of a traveler; the page keeps what is typed.
class PackageTraveler {
  DateTime? get birth => _birth;
  DateTime? _birth;

  DateTime? get passportExpiry => _expiry;
  DateTime? _expiry;
}

/// What is typed on the page, as it is typed.
typedef PackageDetails = ({
  String email,
  String phone,
  List<({String name, String nationality, String passport})> travelers,
  String visaName,
  String visaNationality,
});

enum PackagePaymentOutcome {
  booked,

  /// The package is being paid already, or the page was closed.
  busy,
  seatsMissing,

  /// The customer does not want the new price.
  priceRefused,

  /// A service of the package is gone.
  unavailable,

  /// The customer left the payment or it was refused.
  unpaid,

  /// The server did not answer or refused.
  failed,
}

/// `attemptId` names a payment that was made although nothing was booked.
typedef PackagePayment = ({
  PackagePaymentOutcome outcome,
  String? error,
  int? attemptId,
  PackageReceipt? receipt,
});

/// Fills in, pays and books a package of Scoutly AI: travelers once, seats
/// for each flight, one payment, then one booking for each service.
class PackageCheckoutViewModel extends ViewModel {
  PackageCheckoutViewModel(
    TravelPackageProposal proposal, {
    PackageRepository packages = const PackageRepository(),
    FlightBookingRepository flights = const FlightBookingRepository(),
  })  : _proposal = proposal,
        _packages = packages,
        _seats = flights,
        flights = [for (final item in proposal.flights) PackageFlight(item)] {
    follow(CurrencyService.instance);
    follow(_packages.livePayments);
    if (_packages.livePayments.value == null) _packages.readPaymentMode();
    for (final flight in this.flights) {
      unawaited(loadSeats(flight));
    }
  }

  final PackageRepository _packages;
  final FlightBookingRepository _seats;

  TravelPackageProposal get proposal => _proposal;
  TravelPackageProposal _proposal;

  final List<PackageFlight> flights;

  /// As many as the flight with the most seats needs.
  late final List<PackageTraveler> travelers = [
    for (var i = 0;
        i <
            flights.fold(
                0,
                (most, flight) => flight.item.passengers > most
                    ? flight.item.passengers
                    : most);
        i++)
      PackageTraveler(),
  ];

  /// Help with a visa, when the package has it.
  TravelPackageItem? get visa => _proposal.itemOfType('visa');

  /// Who the page is filled in for; null when nobody is signed in.
  UserModel? get customer => _packages.user;

  /// The server said that no payment is real.
  bool get isSimulated => _packages.livePayments.value == false;

  // Seats

  Future<void> loadSeats(PackageFlight flight) async {
    final result = await _seats.seatMap(flight.id);
    final map = result.data;
    flight
      .._map = map
      .._failed = map == null;
    // Somebody else has these now.
    if (map != null) flight._seats.removeAll(map.occupiedSeats);
    notifyListeners();
  }

  /// Takes or gives up [seat]; there is one for each passenger.
  void tapSeat(PackageFlight flight, String seat) {
    if (!flight._seats.remove(seat)) {
      if (flight.isComplete || _isTaken(flight, seat)) return;
      flight._seats.add(seat);
    }
    notifyListeners();
  }

  static bool _isTaken(PackageFlight flight, String seat) =>
      flight.map?.occupiedSeats.contains(seat) ?? true;

  // Price

  /// Seats with extra legroom cost their fee and the tax, as they do when a
  /// flight is booked alone.
  double get seatFees {
    var fees = 0.0;
    for (final flight in flights) {
      if (flight.map case final map?) {
        fees += flight.seats.where(map.hasExtraLegroom).length *
            map.extraLegroomFee *
            (1 + map.taxRate);
      }
    }
    return double.parse(fees.toStringAsFixed(2));
  }

  double get total => _proposal.total + seatFees;

  // The form

  void setBirth(PackageTraveler traveler, DateTime day) {
    traveler._birth = day;
    notifyListeners();
  }

  void setExpiry(PackageTraveler traveler, DateTime day) {
    traveler._expiry = day;
    notifyListeners();
  }

  static bool isPassportNumber(String text) =>
      RegExp(r'^[A-Za-z0-9]{5,20}$').hasMatch(text.replaceAll(' ', ''));

  /// Whether the customer already tried to pay; from then on the fields tell
  /// what is wrong.
  bool get hasSubmitted => _submitted;
  bool _submitted = false;

  /// False while a date is missing.
  bool check() {
    _submitted = true;
    notifyListeners();
    return travelers.every((traveler) =>
        traveler.birth != null && traveler.passportExpiry != null);
  }

  // Payment

  bool get isPaying => _paying;
  bool _paying = false;

  /// Checks the price, keeps the seats, takes the payment and books. A new
  /// price is only paid after [acceptPrice]; [title] names the payment.
  Future<PackagePayment> pay(
    PackageDetails details, {
    required Future<bool> Function(double total) acceptPrice,
    required Checkout checkout,
    required String title,
    required String language,
  }) async {
    if (_paying || isDisposed) return _ended(PackagePaymentOutcome.busy);
    if (!flights.every((flight) => flight.isComplete)) {
      return _ended(PackagePaymentOutcome.seatsMissing);
    }
    _paying = true;
    notifyListeners();
    final payment = await _pay(details, acceptPrice, checkout, title, language);
    if (payment.outcome != PackagePaymentOutcome.booked) {
      _paying = false;
      notifyListeners();
    }
    return payment;
  }

  Future<PackagePayment> _pay(
    PackageDetails details,
    Future<bool> Function(double total) acceptPrice,
    Checkout checkout,
    String title,
    String language,
  ) async {
    // Never take a payment for an outdated price.
    final quote = await _packages.quote(_proposal);
    final prices = quote.data;
    if (isDisposed) return _ended(PackagePaymentOutcome.busy);
    if (prices == null) {
      return _ended(PackagePaymentOutcome.failed, error: quote.errorMessage);
    }
    if (prices.itemUnavailable) {
      return _ended(PackagePaymentOutcome.unavailable);
    }
    if (prices.priceChanged) {
      final updated = prices.withLivePrices(_proposal);
      final accepted = await acceptPrice(updated.total + seatFees);
      if (!accepted || isDisposed) {
        return _ended(PackagePaymentOutcome.priceRefused);
      }
      _proposal = updated;
      notifyListeners();
    }

    final booked = [for (final flight in flights) _booking(flight, details)];
    for (final (i, flight) in booked.indexed) {
      final held = await _seats.hold(flight.item.listingId, flight.seats);
      if (held.isFailure) {
        await _release();
        await loadSeats(flights[i]);
        return _ended(PackagePaymentOutcome.failed, error: held.errorMessage);
      }
    }

    final charge = customerCharge(total);
    final receipt = isDisposed
        ? null
        : await checkout(
            charge: charge,
            description: title,
            reference: 'package-${_proposal.packageId}',
          );
    if (receipt == null || !receipt.paid) {
      await _release();
      return _ended(PackagePaymentOutcome.unpaid);
    }

    // It is paid, so it is booked even when the page is closed.
    final attemptId = receipt.attemptId;
    final draft = PackageBookingDraft(
      proposal: _proposal,
      flights: booked,
      visa: visa == null
          ? null
          : (
              name: details.visaName.trim(),
              nationality: details.visaNationality.trim(),
            ),
      charge: charge,
      attemptId: attemptId,
      language: language,
    );
    final confirmed = await _packages.confirm(draft);
    final answer = confirmed.data;
    if (answer == null || !answer.ok) {
      await _release();
      return _ended(
        answer?.itemUnavailable ?? false
            ? PackagePaymentOutcome.unavailable
            : PackagePaymentOutcome.failed,
        error: confirmed.errorMessage,
        attemptId: attemptId,
      );
    }
    return _ended(PackagePaymentOutcome.booked,
        attemptId: attemptId, receipt: PackageReceipt.of(draft, answer.body));
  }

  static PackagePayment _ended(
    PackagePaymentOutcome outcome, {
    String? error,
    int? attemptId,
    PackageReceipt? receipt,
  }) =>
      (outcome: outcome, error: error, attemptId: attemptId, receipt: receipt);

  /// The seats go to the travelers in the order of the page; the first one is
  /// who the airline writes to.
  PackageFlightBooking _booking(PackageFlight flight, PackageDetails details) {
    final seats = flight.seats.toList()..sort();
    return (
      item: flight.item,
      seats: seats,
      travelers: [
        for (final (i, seat) in seats.indexed)
          FlightCheckoutPassenger(
            name: details.travelers[i].name.trim(),
            dateOfBirth: DateTimeUtils.isoDay(travelers[i].birth!),
            nationality: details.travelers[i].nationality.trim(),
            passportNumber:
                details.travelers[i].passport.replaceAll(' ', '').toUpperCase(),
            passportExpiry: DateTimeUtils.isoDay(travelers[i].passportExpiry!),
            email: i == 0 ? details.email.trim() : '',
            phone: i == 0 ? details.phone.trim() : '',
            seat: seat,
          ),
      ],
    );
  }

  Future<void> _release() async {
    for (final flight in flights) {
      await _seats.release(flight.id);
    }
  }
}
