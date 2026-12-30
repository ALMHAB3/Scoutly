import '../../../models/flight_checkout_passenger.dart';

/// The fields of a traveler, in the order of the form.
enum TravelerField {
  name,
  dateOfBirth,
  gender,
  nationality,
  passport,
  issuingCountry,
  passportExpiry,
  email,
  phone,
}

/// What is wrong with a field.
enum TravelerProblem {
  missing,
  name,

  /// Too old or too young for an adult, a child or an infant.
  age,
  passport,
  issuingCountry,
  expired,
  email,
  phone,
}

/// A traveler while the form is filled in.
class FlightTraveler {
  FlightTraveler(this.details, {this.isOpen = true});

  /// As it is typed.
  FlightCheckoutPassenger details;

  /// Whether the fields are shown, and not only what is in them.
  bool isOpen;

  FlightTravelerType get type => details.type;
  bool get needsSeat => details.needsSeat;

  /// As it is booked.
  FlightCheckoutPassenger get passenger => details.copyWith(
        name: details.name.trim(),
        dateOfBirth: details.dateOfBirth.trim(),
        nationality: details.nationality.trim(),
        passportNumber: details.passportNumber.trim().toUpperCase(),
        passportIssuingCountry:
            details.passportIssuingCountry.trim().toUpperCase(),
        passportExpiry: details.passportExpiry.trim(),
        email: details.email.trim(),
        phone: details.phone.trim(),
      );

  /// What has to be corrected, in the order of the form. [isContact] tells
  /// whether the airline writes to and calls this traveler, [lastDay] until
  /// when the passport has to be valid.
  Map<TravelerField, TravelerProblem> problems({
    required bool isContact,
    required DateTime departure,
    required DateTime lastDay,
  }) {
    final traveler = passenger;
    final found = {
      TravelerField.name: _nameProblem(traveler.name),
      TravelerField.dateOfBirth: _ageProblem(traveler.dateOfBirth, departure),
      TravelerField.gender: const {'M', 'F', 'X'}.contains(traveler.gender)
          ? null
          : TravelerProblem.missing,
      TravelerField.nationality: _nameProblem(traveler.nationality),
      TravelerField.passport:
          _check(traveler.passportNumber, _passport, TravelerProblem.passport),
      TravelerField.issuingCountry:
          _country.hasMatch(traveler.passportIssuingCountry)
              ? null
              : TravelerProblem.issuingCountry,
      TravelerField.passportExpiry:
          _expiryProblem(traveler.passportExpiry, lastDay),
      TravelerField.email: _check(traveler.email, _email, TravelerProblem.email,
          isNeeded: isContact),
      TravelerField.phone: _check(traveler.phone.replaceAll(_phoneSigns, ''),
          _phone, TravelerProblem.phone,
          isNeeded: isContact),
    };
    return {
      for (final MapEntry(:key, :value) in found.entries)
        if (value != null) key: value,
    };
  }

  static final _name = RegExp(r"^[\p{L}][\p{L} .'\-]*$", unicode: true);
  static final _passport = RegExp(r'^[A-Z0-9]{5,20}$');
  static final _country = RegExp(r'^[A-Z]{2}$');
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _phone = RegExp(r'^\+?\d{7,15}$');
  static final _phoneSigns = RegExp(r'[\s\-()]');

  static TravelerProblem? _check(
      String text, RegExp pattern, TravelerProblem problem,
      {bool isNeeded = true}) {
    if (text.isEmpty) return isNeeded ? TravelerProblem.missing : null;
    return pattern.hasMatch(text) ? null : problem;
  }

  static TravelerProblem? _nameProblem(String text) =>
      _check(text, _name, TravelerProblem.name);

  TravelerProblem? _ageProblem(String text, DateTime departure) {
    final birth = DateTime.tryParse(text);
    if (birth == null) return TravelerProblem.missing;
    final hadBirthday = departure.month > birth.month ||
        departure.month == birth.month && departure.day >= birth.day;
    final age = departure.year - birth.year - (hadBirthday ? 0 : 1);
    final fits = switch (type) {
      FlightTravelerType.adult => age >= 12,
      FlightTravelerType.child => age >= 2 && age < 12,
      FlightTravelerType.infant => age >= 0 && age < 2,
    };
    return fits ? null : TravelerProblem.age;
  }

  static TravelerProblem? _expiryProblem(String text, DateTime lastDay) {
    final expiry = DateTime.tryParse(text);
    if (expiry == null) return TravelerProblem.missing;
    return expiry.isBefore(DateTime(lastDay.year, lastDay.month, lastDay.day))
        ? TravelerProblem.expired
        : null;
  }
}
