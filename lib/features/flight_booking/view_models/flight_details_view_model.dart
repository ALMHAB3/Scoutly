import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/booking/booking_desk.dart';
import '../../../core/booking/charge.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/currency_service.dart';
import '../../../models/flight_booking_model.dart';
import '../../../models/flight_checkout_passenger.dart';
import '../../../models/flight_model.dart';
import '../../../models/flight_search.dart';
import '../../../models/flight_seat_map.dart';
import '../../../models/passport_profile.dart';
import '../data/flight_booking_repository.dart';
import 'flight_traveler.dart';

/// What the customer has to complete next.
enum FlightDetailsStep { travelers, seats, payment }

/// The parts of the price, in US dollars.
typedef FlightPrices = ({
  double fares,
  double seats,
  double extras,
  double taxes,
  double fee,
});

enum FlightPaymentOutcome {
  /// Paid; `draft` is what remains to be confirmed.
  paid,

  /// The flight is being paid already, or the page was closed.
  busy,
  seatsMissing,

  /// The class has too few seats for these travelers.
  classFull,

  /// There is nothing to charge.
  noPrice,

  /// The server does not tell whether the customer travels at that time.
  unverified,

  /// The customer has another trip at that time.
  conflict,

  /// Somebody else took one of the seats.
  seatsGone,

  /// The customer left the checkout or the payment was refused.
  unpaid,

  /// The same, and the seats could not be given back.
  stillHeld,
}

/// `error` is what the server says about it.
typedef FlightPayment = ({
  FlightPaymentOutcome outcome,
  String? error,
  FlightBookingDraft? draft,
});

/// The chosen flight on its way to the payment: class, extras, travelers and
/// seats.
class FlightDetailsViewModel extends ViewModel {
  FlightDetailsViewModel(
    FlightChoice choice, {
    FlightBookingRepository bookings = const FlightBookingRepository(),
  })  : flight = choice.flight,
        _search = choice.search,
        _bookings = bookings {
    follow(CurrencyService.instance);
    if (_bookings.user case final user?) {
      _account = FlightCheckoutPassenger(
          name: user.name, email: user.email, phone: user.phone);
    }
    travelers
        .add(FlightTraveler(_account, isOpen: _account.name.trim().isEmpty));
    while (travelers.length < _search.passengers.clamp(1, maxTravelers)) {
      travelers.add(FlightTraveler(const FlightCheckoutPassenger()));
    }
  }

  /// What the account tells about the first traveler.
  FlightCheckoutPassenger _account = const FlightCheckoutPassenger();

  static const maxTravelers = 9;
  static const _seatsAge = Duration(seconds: 30);

  final FlightModel flight;
  final FlightSearchParams _search;
  final FlightBookingRepository _bookings;

  Timer? _timer;
  VoidCallback? _onSeatLost;

  /// Reads the seats, and again every half minute while the page is open.
  /// [onSeatLost] is called when somebody else took a chosen seat.
  Future<void> start({required VoidCallback onSeatLost}) async {
    _onSeatLost = onSeatLost;
    _timer = Timer.periodic(_seatsAge, (_) => loadSeats());
    await Future.wait([_loadPassport(), loadSeats()]);
  }

  // Seats and classes

  FlightSeatMap? get seatMap => _seatMap;
  FlightSeatMap? _seatMap;

  /// Whether the seats are read for the first time.
  bool get isLoading => _loading;
  bool _loading = true;

  bool get isRefreshing => _refreshing;
  bool _refreshing = false;

  bool get hasSeatError => _seatError;
  bool _seatError = false;

  /// The seats that this customer keeps while paying.
  Set<String> _held = const {};

  Set<String> get takenSeats =>
      _seatMap?.occupiedSeats.difference(_held) ?? const {};

  Future<void> loadSeats() async {
    if (_submitting || _refreshing) return;
    final listing = flight.listingId;
    if (listing == null) {
      debugPrint('Flight ${flight.id} has no seats on the server');
      _loading = false;
      _seatError = true;
      notifyListeners();
      return;
    }
    _refreshing = true;
    if (_seatMap == null) _loading = true;
    notifyListeners();
    final answer = await _bookings.seatMap(listing);
    if (isDisposed) return;
    _refreshing = _loading = false;
    final map = answer.data;
    _seatError = answer.isFailure || map == null;
    var lost = false;
    if (_seatError) {
      debugPrint('Seat map unavailable: ${answer.errorMessage}');
    } else {
      lost = _take(map!);
    }
    notifyListeners();
    if (lost) _onSeatLost?.call();
  }

  /// Reads the seats again after a pull; what was typed stays. False without
  /// an answer.
  Future<bool> refresh() async {
    await loadSeats();
    return !_seatError;
  }

  /// Shows [map]; true when a chosen seat is not free in it.
  bool _take(FlightSeatMap map) {
    _seatMap = map;
    final free = map.seats.difference(takenSeats);
    var lost = false;
    for (final traveler in seated) {
      final seat = traveler.details.seat;
      if (seat == null || free.contains(seat)) continue;
      traveler.details = traveler.details.copyWith(clearSeat: true);
      lost = true;
    }
    _extras.removeWhere((extra) => !map.extras.containsKey(extra));
    if (!map.fares.any((fare) => fare.id == _fareId)) {
      final wanted = _search.seatClass.toLowerCase();
      _fareId = map.fares
          .where((fare) =>
              fare.id.toLowerCase() == wanted ||
              fare.label.toLowerCase() == wanted)
          .firstOrNull
          ?.id;
    }
    return lost;
  }

  /// The chosen class.
  FlightSeatFare? get fare =>
      _seatMap?.fares.where((fare) => fare.id == _fareId).firstOrNull ??
      _seatMap?.fares.firstOrNull;
  String? _fareId;

  /// Whether the class has a seat for everybody.
  bool canChoose(FlightSeatFare fare) =>
      !_submitting && fare.availableSeats >= seated.length;

  void selectFare(FlightSeatFare fare) {
    if (_refreshing || !canChoose(fare)) return;
    _fareId = fare.id;
    notifyListeners();
  }

  /// The part of the plane that is shown.
  FlightSeatCabin? get cabin =>
      _seatMap?.cabins.where((cabin) => cabin.id == _cabinId).firstOrNull ??
      _seatMap?.cabins.firstOrNull;
  String? _cabinId;

  void selectCabin(FlightSeatCabin cabin) {
    _cabinId = cabin.id;
    notifyListeners();
  }

  /// The keys of the chosen extras.
  Set<String> get extras => _extras;
  final _extras = <String>{};

  void setExtra(String extra, bool chosen) {
    chosen ? _extras.add(extra) : _extras.remove(extra);
    notifyListeners();
  }

  // Travelers

  /// Adults, then children, then infants. The first one is the contact.
  final travelers = <FlightTraveler>[];

  /// Those who need a seat.
  List<FlightTraveler> get seated =>
      [...travelers.where((traveler) => traveler.needsSeat)];

  int count(FlightTravelerType type) =>
      travelers.where((traveler) => traveler.type == type).length;

  /// How many can sit in the chosen class.
  int get maxSeated =>
      (fare?.availableSeats ?? maxTravelers).clamp(1, maxTravelers);

  bool canAdd(FlightTravelerType type) =>
      !_submitting &&
      (type == FlightTravelerType.infant
          ? count(type) < count(FlightTravelerType.adult)
          : seated.length < maxSeated);

  bool canRemove(FlightTravelerType type) =>
      !_submitting && count(type) > (type == FlightTravelerType.adult ? 1 : 0);

  void add(FlightTravelerType type) {
    if (!canAdd(type)) return;
    final after =
        travelers.lastIndexWhere((other) => other.type.index <= type.index);
    travelers.insert(
        after + 1, FlightTraveler(FlightCheckoutPassenger(type: type)));
    notifyListeners();
  }

  /// Removes the last one of [type]. Every infant left keeps an adult.
  void remove(FlightTravelerType type) {
    if (!canRemove(type)) return;
    _removeLast(type);
    if (count(FlightTravelerType.infant) > count(FlightTravelerType.adult)) {
      _removeLast(FlightTravelerType.infant);
    }
    notifyListeners();
  }

  void _removeLast(FlightTravelerType type) => travelers
      .removeAt(travelers.lastIndexWhere((traveler) => traveler.type == type));

  void update(FlightTraveler traveler, FlightCheckoutPassenger details) {
    traveler.details = details;
    notifyListeners();
  }

  void toggle(FlightTraveler traveler) {
    traveler.isOpen = !traveler.isOpen;
    notifyListeners();
  }

  /// Whether the account has a passport that the first traveler does not show.
  bool get offersSavedPassport => switch (_passport) {
        final passport? => !_isSame(
            travelers.first.details, _filledIn(travelers.first, passport)),
        null => false,
      };
  PassportProfile? _passport;

  /// Fills in the first traveler, unless the customer was faster.
  Future<void> _loadPassport() async {
    if (_bookings.user == null) return;
    final passport = (await _bookings.passport()).data;
    if (passport == null || passport.passportNumber.isEmpty) return;
    _passport = passport;
    final first = travelers.first;
    if (_isSame(first.details, _account)) {
      first.details = _filledIn(first, passport);
      // Something may be missing or over.
      first.isOpen = first.isOpen || _problemsOf(first).isNotEmpty;
    }
    notifyListeners();
  }

  /// Fills in the first traveler.
  void useSavedPassport() {
    final passport = _passport;
    if (passport == null) return;
    travelers.first
      ..isOpen = true
      ..details = _filledIn(travelers.first, passport);
    notifyListeners();
  }

  static FlightCheckoutPassenger _filledIn(
          FlightTraveler traveler, PassportProfile passport) =>
      traveler.details.copyWith(
        name: passport.fullName.isEmpty ? null : passport.fullName,
        dateOfBirth: passport.dateOfBirth,
        gender: passport.gender,
        nationality: passport.nationality,
        passportNumber: passport.passportNumber,
        passportIssuingCountry: passport.issuingCountry,
        passportExpiry: passport.passportExpiry,
      );

  /// Whether the same is written in both; the seat does not count.
  static bool _isSame(FlightCheckoutPassenger a, FlightCheckoutPassenger b) =>
      mapEquals(a.copyWith(clearSeat: true).toJson(),
          b.copyWith(clearSeat: true).toJson());

  TravelerProblem? problemOf(FlightTraveler traveler, TravelerField field) =>
      _problemsOf(traveler)[field];

  Map<TravelerField, TravelerProblem> _problemsOf(FlightTraveler traveler) =>
      traveler.problems(
        isContact: identical(traveler, travelers.first),
        departure: flight.departureTime,
        lastDay: _search.returnDate ?? flight.arrivalTime,
      );

  // The seat of each traveler

  /// Which of the [seated] travelers gets the next seat.
  int get activeSeat => _activeSeat.clamp(0, seated.length - 1);
  int _activeSeat = 0;

  void chooseSeatFor(int index) {
    _activeSeat = index;
    notifyListeners();
  }

  /// Gives [seat] to the active traveler, or takes it back. False when it
  /// cannot be chosen.
  bool tapSeat(String seat) {
    if (_submitting ||
        _loading ||
        _refreshing ||
        _seatMap == null ||
        takenSeats.contains(seat)) {
      return false;
    }
    final seated = this.seated;
    final active = seated[activeSeat];
    final owner = _ownerOf(seat);
    if (owner != null) owner.details = owner.details.copyWith(clearSeat: true);
    if (!identical(owner, active)) {
      active.details = active.details.copyWith(seat: seat);
      _activateMissing();
    }
    notifyListeners();
    return true;
  }

  FlightTraveler? _ownerOf(String seat) =>
      seated.where((traveler) => traveler.details.seat == seat).firstOrNull;

  bool get _hasAllSeats =>
      seated.every((traveler) => traveler.details.seat != null);

  void _activateMissing() {
    final missing =
        seated.indexWhere((traveler) => traveler.details.seat == null);
    if (missing != -1) _activeSeat = missing;
  }

  // Price

  FlightPrices get prices {
    final map = _seatMap;
    final fares = (fare?.price ?? 0) * seated.length;
    if (map == null) {
      return (fares: fares, seats: 0, extras: 0, taxes: 0, fee: 0);
    }
    final roomy = seated.where((traveler) => switch (traveler.details.seat) {
          final seat? => map.hasExtraLegroom(seat),
          null => false,
        });
    final seats = roomy.length * map.extraLegroomFee;
    final extras =
        _extras.fold(0.0, (sum, extra) => sum + (map.extras[extra] ?? 0));
    return (
      fares: fares,
      seats: seats,
      extras: extras,
      taxes: (fares + seats + extras) * map.taxRate,
      fee: map.bookingFee,
    );
  }

  /// What the customer pays, in their own currency when there is a rate.
  Charge get charge {
    final (:fares, :seats, :extras, :taxes, :fee) = prices;
    return customerCharge(fares + seats + extras + taxes + fee);
  }

  // To the payment

  /// Whether the customer already tried to go on; from then on the fields
  /// tell what is wrong.
  bool get hasSubmitted => _submitted;
  bool _submitted = false;

  /// The first field to correct.
  (FlightTraveler, TravelerField)? get firstProblem {
    for (final traveler in travelers) {
      if (_problemsOf(traveler).keys.firstOrNull case final field?) {
        return (traveler, field);
      }
    }
    return null;
  }

  /// Whether the customer tried to go on without a seat for everybody.
  bool get isSeatMissing => _seatsAsked && (_seatError || !_hasAllSeats);
  bool _seatsAsked = false;

  /// What comes next. Opens the travelers with something to correct.
  FlightDetailsStep check() {
    _submitted = true;
    var step = FlightDetailsStep.payment;
    for (final traveler in travelers) {
      if (_problemsOf(traveler).isEmpty) continue;
      traveler.isOpen = true;
      step = FlightDetailsStep.travelers;
    }
    if (step == FlightDetailsStep.payment &&
        (_seatMap == null || _seatError || _loading || !_hasAllSeats)) {
      _seatsAsked = true;
      _activateMissing();
      step = FlightDetailsStep.seats;
    }
    notifyListeners();
    return step;
  }

  /// Whether the customer accepts the rules of the fare.
  bool get acceptsRules => _acceptsRules;
  bool _acceptsRules = false;
  set acceptsRules(bool value) {
    _acceptsRules = value;
    notifyListeners();
  }

  bool get isSubmitting => _submitting;
  bool _submitting = false;

  /// Keeps the seats and takes the payment.
  Future<FlightPayment> pay(Checkout checkout) async {
    final fare = this.fare, listing = flight.listingId;
    if (_submitting || isDisposed || fare == null || listing == null) {
      return _ended(FlightPaymentOutcome.busy);
    }
    if (!_hasAllSeats) return _ended(FlightPaymentOutcome.seatsMissing);
    if (fare.availableSeats < seated.length) {
      return _ended(FlightPaymentOutcome.classFull);
    }
    final charge = this.charge;
    if (!charge.amount.isFinite || charge.amount <= 0) {
      return _ended(FlightPaymentOutcome.noPrice);
    }
    final draft = FlightBookingDraft(
      flight: flight,
      passengerCount: seated.length,
      seatClass: fare.id,
      seats: [for (final traveler in seated) traveler.details.seat!]..sort(),
      returnDate: _search.returnDate,
      totalPrice: charge.amount,
      currencyCode: charge.currency,
      extras: [..._extras]..sort(),
      travelers: [for (final traveler in travelers) traveler.passenger],
    );
    _submitting = true;
    notifyListeners();
    final payment = await _pay(draft, listing, checkout);
    if (payment.outcome != FlightPaymentOutcome.paid) {
      _submitting = false;
      _held = const {};
      notifyListeners();
      if (_needsSeats.contains(payment.outcome) && !isDisposed) {
        unawaited(loadSeats());
      }
    }
    return payment;
  }

  /// The seats may have changed after these.
  static const _needsSeats = {
    FlightPaymentOutcome.seatsGone,
    FlightPaymentOutcome.unpaid,
    FlightPaymentOutcome.stillHeld,
  };

  Future<FlightPayment> _pay(
      FlightBookingDraft draft, String listing, Checkout checkout) async {
    final free = await _bookings.isFree(flight, returnDate: draft.returnDate);
    if (isDisposed) return _ended(FlightPaymentOutcome.busy);
    if (free.isFailure) {
      return _ended(FlightPaymentOutcome.unverified, error: free.errorMessage);
    }
    if (free.data != true) return _ended(FlightPaymentOutcome.conflict);

    final hold = await _bookings.hold(listing, draft.seats);
    if (hold.isFailure) {
      return _ended(FlightPaymentOutcome.seatsGone, error: hold.errorMessage);
    }
    _held = {...draft.seats};
    notifyListeners();

    final receipt = isDisposed
        ? null
        : await checkout(
            charge: (amount: draft.totalPrice, currency: draft.currencyCode),
            description: '${flight.flightNumber} · ${draft.travelers.length}',
            reference:
                'flight-$listing-${DateTime.now().microsecondsSinceEpoch}',
          );
    if (receipt == null || !receipt.paid) {
      final release = await _bookings.release(listing);
      return release.isFailure
          ? _ended(FlightPaymentOutcome.stillHeld, error: release.errorMessage)
          : _ended(FlightPaymentOutcome.unpaid);
    }
    return _ended(FlightPaymentOutcome.paid,
        draft: draft.paidBy(receipt.attemptId));
  }

  static FlightPayment _ended(FlightPaymentOutcome outcome,
          {String? error, FlightBookingDraft? draft}) =>
      (outcome: outcome, error: error, draft: draft);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
