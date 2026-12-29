import 'flight_model.dart';

/// Seeded sample flights for the Libya routes Scoutly sells.
///
/// Rows noted with [_real] use the airline's published flight number and
/// times. Rows noted with [_ph] use the real airline and route with invented
/// times. Every fare here is a placeholder.
const String _real = 'Real published schedule. Fare is a placeholder.';
const String _ph = 'Placeholder schedule and fare. Not a live timetable.';

class _R {
  const _R(this.airline, this.code, this.number, this.from, this.to,
      this.dep, this.arr, this.price, this.note);
  final String airline;
  final String code;
  final String number;
  final String from;
  final String to;
  final String dep;
  final String arr;
  final double price;
  final String note;
}

const Map<String, String> _city = {
  'IST': 'Istanbul',
  'MRA': 'Misrata',
  'MJI': 'Tripoli (Mitiga)',
  'AMM': 'Amman',
  'TUN': 'Tunis',
  'CAI': 'Cairo',
};

const List<_R> _sampleFlights = <_R>[
  _R('Turkish Airlines', 'TK', 'TK1145', 'IST', 'MRA', '11:30', '14:25', 245, _real),
  _R('Turkish Airlines', 'TK', 'TK1146', 'MRA', 'IST', '16:25', '19:15', 245, _real),
  _R('Turkish Airlines', 'TK', 'TK639', 'IST', 'MJI', '08:00', '10:05', 260, _real),
  _R('Turkish Airlines', 'TK', 'TK640', 'MJI', 'IST', '12:05', '16:20', 260, _real),
  _R('Royal Jordanian', 'RJ', 'RJ 513', 'AMM', 'MJI', '02:15', '05:40', 310, _ph),
  _R('Royal Jordanian', 'RJ', 'RJ 514', 'MJI', 'AMM', '07:00', '10:20', 310, _ph),
  _R('MedSky Airways', '', 'MedSky 201', 'TUN', 'MRA', '09:10', '11:35', 180, _ph),
  _R('MedSky Airways', '', 'MedSky 202', 'MRA', 'TUN', '12:40', '14:55', 180, _ph),
  _R('MedSky Airways', '', 'MedSky 211', 'TUN', 'MJI', '08:20', '10:30', 190, _ph),
  _R('MedSky Airways', '', 'MedSky 212', 'MJI', 'TUN', '11:45', '13:50', 190, _ph),
  _R('EgyptAir', 'MS', 'MS 821', 'CAI', 'MRA', '07:30', '10:15', 210, _ph),
  _R('EgyptAir', 'MS', 'MS 822', 'MRA', 'CAI', '11:30', '14:20', 210, _ph),
  _R('Air Cairo', 'SM', 'SM 121', 'CAI', 'MJI', '06:45', '09:25', 220, _ph),
  _R('Air Cairo', 'SM', 'SM 122', 'MJI', 'CAI', '10:40', '13:15', 220, _ph),
  _R('Libyan Airlines', 'LN', 'LN 301', 'MRA', 'MJI', '10:00', '11:00', 95, _ph),
  _R('Libyan Airlines', 'LN', 'LN 302', 'MJI', 'MRA', '17:30', '18:30', 95, _ph),
];

const Map<String, String> _alias = {
  'MRA': 'MRA', 'MISRATA': 'MRA', 'MISURATA': 'MRA',
  'MJI': 'MJI', 'TIP': 'MJI', 'TRIPOLI': 'MJI',
  'IST': 'IST', 'ISTANBUL': 'IST',
  'AMM': 'AMM', 'AMMAN': 'AMM',
  'TUN': 'TUN', 'TUNIS': 'TUN',
  'CAI': 'CAI', 'CAIRO': 'CAI',
};

String? _code(String? code, String? city) {
  for (final raw in <String?>[code, city]) {
    final key = (raw ?? '').trim().toUpperCase();
    if (key.isEmpty) continue;
    final hit = _alias[key];
    if (hit != null) return hit;
  }
  return null;
}

DateTime _at(DateTime day, String hhmm) {
  final parts = hhmm.split(':');
  return DateTime(day.year, day.month, day.day, int.parse(parts[0]),
      int.parse(parts[1]));
}

/// Sample flights for the requested route, or an empty list when the route is
/// not one of the seeded Libya routes.
List<FlightModel> sampleFlights({
  required String originCode,
  required String destinationCode,
  String? originCity,
  String? destinationCity,
  DateTime? departureDate,
}) {
  final from = _code(originCode, originCity);
  final to = _code(destinationCode, destinationCity);
  if (from == null || to == null) return const <FlightModel>[];
  final day = departureDate ?? DateTime.now();
  final out = <FlightModel>[];
  for (final row in _sampleFlights) {
    if (row.from != from || row.to != to) continue;
    final dep = _at(day, row.dep);
    var arr = _at(day, row.arr);
    if (!arr.isAfter(dep)) arr = arr.add(const Duration(days: 1));
    out.add(FlightModel(
      id: 'sample-${row.number}-${row.from}${row.to}-'
          '${day.year}${day.month}${day.day}',
      airline: row.airline,
      airlineCode: row.code,
      flightNumber: row.number,
      originCode: row.from,
      originCity: _city[row.from] ?? row.from,
      destinationCode: row.to,
      destinationCity: _city[row.to] ?? row.to,
      departureTime: dep,
      arrivalTime: arr,
      durationMinutes: arr.difference(dep).inMinutes,
      isDirect: true,
      stops: 0,
      economyPrice: row.price,
      businessPrice: row.price * 2.6,
      firstPrice: row.price * 3.8,
      seatsAvailable: 9,
      airlineLogoUrl: null,
      aircraftName: '',
      source: 'sample',
      scheduleNote: row.note,
    ));
  }
  return out;
}
