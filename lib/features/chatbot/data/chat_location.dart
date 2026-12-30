import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

final _locationIntent = RegExp(
  r'\b(?:where am i|my location|near me|nearby|around me|closest|nearest)\b|موقعي|مكاني|أين أنا|بالقرب مني|قريب مني|قريبة مني|أماكن قريبة|الأماكن القريبة|حولِي',
  caseSensitive: false,
);

/// Whether [message] is about the place where the customer is.
bool asksAboutLocation(String message) => _locationIntent.hasMatch(message);

/// Where the customer is, for the server. Null when the app may not know it;
/// a talk never asks for the permission.
Future<Map<String, Object?>?> allowedLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      return null;
    }
    final position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.low,
      timeLimit: const Duration(seconds: 4),
    );
    return {
      'latitude': position.latitude,
      'longitude': position.longitude,
      ...await _placeAt(position.latitude, position.longitude),
    };
  } catch (_) {
    return null;
  }
}

/// The names of the place, or nothing where the phone cannot tell them.
Future<Map<String, String>> _placeAt(double latitude, double longitude) async {
  try {
    final placemarks = await Geocoding()
        .placemarkFromCoordinates(latitude, longitude)
        .timeout(const Duration(seconds: 5));
    if (placemarks.isEmpty) return const {};
    final place = placemarks.first;
    return {
      for (final (key, value) in [
        ('locality', place.locality),
        ('sub_locality', place.subLocality),
        ('administrative_area', place.administrativeArea),
        ('country', place.country),
        ('country_code', place.isoCountryCode),
      ])
        if (value != null && value.trim().isNotEmpty) key: value.trim(),
    };
  } catch (_) {
    return const {};
  }
}
