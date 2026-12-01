import 'aircraft.dart';
import 'airbus_a320.dart';
import 'atr72.dart';

/// Seat letters per layout, as airlines print them on the seats.
const Map<String, List<String>> aircraftLayoutLetters = {
  '2-2': ['A', 'B', 'C', 'D'],
  '3-3': ['A', 'B', 'C', 'D', 'E', 'F'],
  '2-4-2': ['A', 'C', 'D', 'E', 'F', 'G', 'H', 'K'],
};

Aircraft _type(
        String id, String name, String layout, int rows, Set<int> legroom) =>
    Aircraft(
      id: id,
      name: name,
      seatLayout: layout,
      letters: aircraftLayoutLetters[layout]!,
      rowCount: rows,
      exitRows: legroom.where((row) => row != 1).toSet(),
      legroomRows: legroom,
    );

/// Aircraft flown by Libyan airlines, with a typical all-economy seat map.
/// Must match AircraftCatalog.java on the backend.
final List<Aircraft> libyanFleetAircraft = [
  // Regional aircraft, 2-2.
  _type('atr42', 'ATR 42', '2-2', 12, {1, 6}),
  atr72,
  _type('dash8_300', 'De Havilland Dash 8-300', '2-2', 13, {1, 7}),
  _type('crj200', 'Bombardier CRJ200', '2-2', 13, {1, 7}),
  _type('crj900', 'Bombardier CRJ900', '2-2', 22, {1, 11}),
  _type('embraer_e170', 'Embraer E170', '2-2', 19, {1, 10}),
  _type('embraer_e190', 'Embraer E190', '2-2', 25, {1, 12}),
  // Single-aisle jets, 3-3.
  _type('airbus_a319', 'Airbus A319', '3-3', 24, {1, 10}),
  airbusA320,
  _type('airbus_a320neo', 'Airbus A320neo', '3-3', 30, {1, 11, 12}),
  _type('airbus_a321', 'Airbus A321', '3-3', 36, {1, 10, 22}),
  _type('boeing_737_300', 'Boeing 737-300', '3-3', 24, {1, 11}),
  _type('boeing_737_400', 'Boeing 737-400', '3-3', 28, {1, 13, 14}),
  _type('boeing_737_800', 'Boeing 737-800', '3-3', 32, {1, 15, 16}),
  // Twin-aisle jets, 2-4-2.
  _type('airbus_a300_600', 'Airbus A300-600', '2-4-2', 31, {1, 14}),
  _type('airbus_a330_200', 'Airbus A330-200', '2-4-2', 32, {1, 14}),
  _type('airbus_a330_300', 'Airbus A330-300', '2-4-2', 36, {1, 16}),
];

/// The aircraft with [id]; for older listings without a model, the default
/// aircraft for their seat layout.
Aircraft aircraftFor(String? id, {String? seatLayout}) {
  for (final aircraft in libyanFleetAircraft) {
    if (aircraft.id == id) return aircraft;
  }
  final layout = (seatLayout ?? '').replaceAll(' ', '').toLowerCase();
  if (layout == '2-2') return atr72;
  if (layout == '2-4-2') {
    return libyanFleetAircraft.firstWhere((a) => a.id == 'airbus_a330_200');
  }
  return airbusA320;
}
