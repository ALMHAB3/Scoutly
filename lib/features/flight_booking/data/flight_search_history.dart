import 'package:shared_preferences/shared_preferences.dart';

/// Where the customer last searched a flight to; offered again by the page
/// that opens the search.
class FlightSearchHistory {
  static const _codeKey = 'last_flight_dest_code';
  static const _cityKey = 'last_flight_dest_city';

  static Future<({String code, String city})?> lastDestination() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_codeKey);
    final city = prefs.getString(_cityKey);
    if (code == null || city == null) return null;
    return (code: code, city: city);
  }

  static Future<void> saveDestination(String code, String city) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_codeKey, code);
    await prefs.setString(_cityKey, city);
  }
}
