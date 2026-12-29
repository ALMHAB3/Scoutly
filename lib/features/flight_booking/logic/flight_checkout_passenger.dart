import 'package:flutter/foundation.dart';

/// Passenger age category. Adults and children each need a seat; an infant
/// travels on an adult's lap.
enum FlightTravelerType { adult, child, infant }

/// One traveler's details as entered in Trip Details (same fields as the
/// former Passengers screen) plus the seat chosen for them.
@immutable
class FlightCheckoutPassenger {
  final FlightTravelerType type;
  final String name;
  final String dateOfBirth;
  final String gender;
  final String nationality;
  final String passportNumber;
  final String passportIssuingCountry;
  final String passportExpiry;
  final String email;
  final String phone;

  /// Seat assigned on the deck map; null for infants or when no seat map.
  final String? seat;

  const FlightCheckoutPassenger({
    this.type = FlightTravelerType.adult,
    this.name = '',
    this.dateOfBirth = '',
    this.gender = '',
    this.nationality = '',
    this.passportNumber = '',
    this.passportIssuingCountry = '',
    this.passportExpiry = '',
    this.email = '',
    this.phone = '',
    this.seat,
  });

  bool get needsSeat => type != FlightTravelerType.infant;

  /// API payload for POST /bookings/confirm and POST /trips; the backend
  /// encrypts these identity fields before persisting them.
  Map<String, Object?> toJson() => {
        'type': type.name,
        'name': name,
        'date_of_birth': dateOfBirth,
        if (gender.isNotEmpty) 'gender': gender,
        'nationality': nationality,
        'passport_number': passportNumber,
        if (passportIssuingCountry.isNotEmpty)
          'passport_issuing_country': passportIssuingCountry,
        'passport_expiry': passportExpiry,
        if (email.isNotEmpty) 'email': email,
        if (phone.isNotEmpty) 'phone': phone,
        if (seat != null) 'seat': seat,
      };

  FlightCheckoutPassenger copyWith({
    FlightTravelerType? type,
    String? name,
    String? dateOfBirth,
    String? gender,
    String? nationality,
    String? passportNumber,
    String? passportIssuingCountry,
    String? passportExpiry,
    String? email,
    String? phone,
    String? seat,
    bool clearSeat = false,
  }) =>
      FlightCheckoutPassenger(
        type: type ?? this.type,
        name: name ?? this.name,
        dateOfBirth: dateOfBirth ?? this.dateOfBirth,
        gender: gender ?? this.gender,
        nationality: nationality ?? this.nationality,
        passportNumber: passportNumber ?? this.passportNumber,
        passportIssuingCountry:
            passportIssuingCountry ?? this.passportIssuingCountry,
        passportExpiry: passportExpiry ?? this.passportExpiry,
        email: email ?? this.email,
        phone: phone ?? this.phone,
        seat: clearSeat ? null : (seat ?? this.seat),
      );
}
