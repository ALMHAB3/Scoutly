/// A day plan made by the server (`itinerary` chat event). The app only
/// shows it: places, order and times never come from the AI text.
class ItineraryPlan {
  final Map<String, dynamic> _json;
  final List<ItineraryDay> days;

  ItineraryPlan._(this._json, this.days);

  /// Null unless the data is a plan with at least one stop.
  static ItineraryPlan? tryParse(Map<String, dynamic>? json) {
    if (json == null || json['type'] != 'itinerary') return null;
    try {
      final days = [
        for (final day in _maps(json['days'])) ItineraryDay._(day),
      ].where((day) => day.stops.isNotEmpty).toList();
      return days.isEmpty ? null : ItineraryPlan._(json, days);
    } on Object {
      return null;
    }
  }

  /// The server's answer as it came, for keeping the plan.
  Map<String, dynamic> toJson() => _json;

  String city(String language) => _name(_json, 'city', language);

  bool get travelTimesEstimated => _json['travel_source'] != 'osrm';
  String? get attribution => _json['travel_attribution'] as String?;

  (double, double)? get start {
    final start = _json['start'];
    if (start is! Map ||
        start['latitude'] is! num ||
        start['longitude'] is! num) {
      return null;
    }
    return (
      (start['latitude'] as num).toDouble(),
      (start['longitude'] as num).toDouble(),
    );
  }

  int get stopCount => days.fold(0, (sum, day) => sum + day.stops.length);
  int get travelMinutes => days.fold(0, (sum, day) => sum + day.travelMinutes);

  List<String> warnings(String language) => warningsOf(_json, language);

  /// Also for an answer without stops, where they say why there is no plan.
  static List<String> warningsOf(Map<String, dynamic> json, String language) =>
      [
        for (final item in _maps(json['warnings']))
          _localized(item['message'], language),
      ].where((text) => text.isNotEmpty).toList();

  /// Places left out of the plan, each with the reason.
  List<(String, String)> leftOut(String language) => [
        for (final key in const ['dropped', 'not_scheduled'])
          for (final item in _maps(_json[key]))
            (
              _name(item, 'name', language),
              _localized(item['reason'], language)
            ),
      ];
}

class ItineraryDay {
  final int number;
  final DateTime? date;
  final int travelMinutes;
  final double travelKm;
  final List<ItineraryStop> stops;

  ItineraryDay._(Map<String, dynamic> json)
      : number = (json['day'] as num).toInt(),
        date = DateTime.tryParse('${json['date'] ?? ''}'),
        travelMinutes = _number(json['totals'], 'travel_minutes').toInt(),
        travelKm = _number(json['totals'], 'travel_km').toDouble(),
        stops = [
          for (final stop in _maps(json['stops'])) ItineraryStop._(stop),
        ];
}

class ItineraryStop {
  final Map<String, dynamic> _json;
  final String id;
  final double latitude;
  final double longitude;
  final String arrival;
  final String visitStart;
  final String departure;
  final int travelMinutes;
  final double travelKm;

  ItineraryStop._(this._json)
      : id = '${_json['id']}',
        latitude = (_json['latitude'] as num).toDouble(),
        longitude = (_json['longitude'] as num).toDouble(),
        arrival = _json['arrival'] as String,
        visitStart = _json['visit_start'] as String,
        departure = _json['departure'] as String,
        travelMinutes = (_json['travel_minutes'] as num).toInt(),
        travelKm = (_json['travel_km'] as num).toDouble();

  String name(String language) => _name(_json, 'name', language);
  String reason(String language) => _localized(_json['reason'], language);

  /// Whether the visit was checked against known opening hours.
  bool get hoursConfirmed => _json['hours_status'] == 'within_hours';
  String? get hoursText => _json['opening_hours_text'] as String?;
  num? get entryFee => _json['entry_fee'] as num?;

  /// Each part of the score: its key, its points and the most it can give.
  /// The points are null when there is no data for that part.
  List<(String, int?, int)> get scoreParts {
    final breakdown = _json['score_breakdown'];
    if (breakdown is! Map) return const [];
    return [
      for (final entry in breakdown.entries)
        if (entry.value is Map)
          (
            '${entry.key}',
            entry.value['value'] == null
                ? null
                : (_number(entry.value, 'points') * 100).round(),
            (_number(entry.value, 'weight') * 100).round(),
          ),
    ];
  }
}

List<Map<String, dynamic>> _maps(Object? value) => [
      if (value is List)
        for (final item in value)
          if (item is Map) Map<String, dynamic>.from(item),
    ];

num _number(Object? map, String key) =>
    map is Map && map[key] is num ? map[key] as num : 0;

String _localized(Object? value, String language) => value is Map
    ? '${value[language == 'ar' ? 'ar' : 'en'] ?? value['en'] ?? ''}'
    : '';

String _name(Map<String, dynamic> json, String key, String language) {
  final arabic = '${json['${key}_ar'] ?? ''}';
  return language == 'ar' && arabic.isNotEmpty ? arabic : '${json[key] ?? ''}';
}
