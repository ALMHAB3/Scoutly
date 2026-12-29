import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_traveler.dart';
import 'package:scoutly/models/flight_checkout_passenger.dart';

const _complete = FlightCheckoutPassenger(
  name: 'Salem Ali',
  dateOfBirth: '1990-04-12',
  gender: 'M',
  nationality: 'Libyan',
  passportNumber: 'ya1234567',
  passportIssuingCountry: 'ly',
  passportExpiry: '2031-01-01',
  email: 'a@example.com',
  phone: '091 123-4567',
);

void main() {
  Map<TravelerField, TravelerProblem> problems(FlightCheckoutPassenger details,
          {bool isContact = true}) =>
      FlightTraveler(details).problems(
        isContact: isContact,
        departure: DateTime(2027, 9, 5, 6),
        lastDay: DateTime(2027, 9, 9, 23),
      );

  test('a complete traveler has no problems', () {
    expect(problems(_complete), isEmpty);
  });

  test('only the first traveler needs an address and a number', () {
    const empty = FlightCheckoutPassenger();
    final missing = {
      TravelerField.name: TravelerProblem.missing,
      TravelerField.dateOfBirth: TravelerProblem.missing,
      TravelerField.gender: TravelerProblem.missing,
      TravelerField.nationality: TravelerProblem.missing,
      TravelerField.passport: TravelerProblem.missing,
      TravelerField.issuingCountry: TravelerProblem.issuingCountry,
      TravelerField.passportExpiry: TravelerProblem.missing,
    };
    expect(problems(empty, isContact: false), missing);
    expect(problems(empty), {
      ...missing,
      TravelerField.email: TravelerProblem.missing,
      TravelerField.phone: TravelerProblem.missing,
    });
    // In the order of the form, so that the first one is shown.
    expect(problems(empty).keys, TravelerField.values);
  });

  test('says what is wrong', () {
    expect(
        problems(_complete.copyWith(
          name: 'Salem 2',
          nationality: '-',
          passportNumber: 'AB1',
          passportIssuingCountry: 'LBY',
          email: 'a@b',
          phone: '12',
        )),
        {
          TravelerField.name: TravelerProblem.name,
          TravelerField.nationality: TravelerProblem.name,
          TravelerField.passport: TravelerProblem.passport,
          TravelerField.issuingCountry: TravelerProblem.issuingCountry,
          TravelerField.email: TravelerProblem.email,
          TravelerField.phone: TravelerProblem.phone,
        });
    expect(problems(_complete.copyWith(name: "سالم  O'Neil-Ali Jr.")), isEmpty);
    // What is given has to be right for the others too.
    expect(problems(_complete.copyWith(email: 'a@b'), isContact: false),
        {TravelerField.email: TravelerProblem.email});
  });

  test('the passport is valid until the last day', () {
    expect(problems(_complete.copyWith(passportExpiry: '2027-09-08')),
        {TravelerField.passportExpiry: TravelerProblem.expired});
    expect(problems(_complete.copyWith(passportExpiry: '2027-09-09')), isEmpty);
  });

  test('the age fits the type on the day of the flight', () {
    const wrong = {TravelerField.dateOfBirth: TravelerProblem.age};
    for (final (type, day, result) in [
      (FlightTravelerType.adult, '2015-09-05', const {}),
      (FlightTravelerType.adult, '2015-09-06', wrong),
      (FlightTravelerType.child, '2015-09-06', const {}),
      (FlightTravelerType.child, '2015-09-05', wrong),
      (FlightTravelerType.child, '2025-09-05', const {}),
      (FlightTravelerType.child, '2025-09-06', wrong),
      (FlightTravelerType.infant, '2025-09-06', const {}),
      (FlightTravelerType.infant, '2025-09-05', wrong),
      (FlightTravelerType.infant, '2027-09-06', wrong),
    ]) {
      expect(problems(_complete.copyWith(type: type, dateOfBirth: day)), result,
          reason: '$type $day');
    }
  });

  test('is sent without spaces around, the passport in capitals', () {
    final passenger = FlightTraveler(_complete.copyWith(
      name: ' Salem Ali ',
      passportNumber: ' ya1234567',
      phone: '0911234567 ',
      seat: '1A',
    )).passenger;
    expect(passenger.name, 'Salem Ali');
    expect(passenger.passportNumber, 'YA1234567');
    expect(passenger.passportIssuingCountry, 'LY');
    expect(passenger.phone, '0911234567');
    expect(passenger.seat, '1A');
  });
}
