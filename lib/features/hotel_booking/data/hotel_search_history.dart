import 'package:shared_preferences/shared_preferences.dart';

/// The city the customer last searched a hotel in; offered again by the page
/// that opens the search.
class HotelSearchHistory {
  static const _cityKey = 'last_hotel_city';

  static Future<String?> lastCity() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_cityKey);
  }

  static Future<void> saveCity(String city) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cityKey, city);
  }
}
