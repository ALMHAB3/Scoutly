import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'current_location_service.dart';

abstract final class LocationSettingsService {
  static const bool isSupported = !kIsWeb;

  /// Opens the page where the customer can change what [error] says: the
  /// permission of the app, or the location of the whole phone.
  static Future<bool> openFor(CurrentLocationError error) => switch (error) {
        CurrentLocationError.permissionDenied ||
        CurrentLocationError.permissionDeniedForever =>
          openAppSettings(),
        CurrentLocationError.serviceDisabled ||
        CurrentLocationError.unableToDetermine =>
          openLocationSettings(),
      };

  static Future<bool> openLocationSettings() => openSafely(
        isWeb: kIsWeb,
        open: Geolocator.openLocationSettings,
      );

  static Future<bool> openAppSettings() => openSafely(
        isWeb: kIsWeb,
        open: Geolocator.openAppSettings,
      );

  @visibleForTesting
  static Future<bool> openSafely({
    required bool isWeb,
    required Future<bool> Function() open,
  }) async {
    if (isWeb) return false;
    try {
      return await open();
    } catch (_) {
      return false;
    }
  }
}
