import 'package:geolocator/geolocator.dart';

export 'package:geolocator/geolocator.dart' show LocationPermission;

/// The location service of a phone.
class PhoneLocation extends GeolocatorPlatform {
  /// Takes the place of the real one.
  PhoneLocation.install() {
    GeolocatorPlatform.instance = this;
  }

  bool isOn = true;
  LocationPermission permission = LocationPermission.whileInUse;
  bool isBroken = false;

  /// What the customer was asked for or shown.
  final calls = <String>[];

  @override
  Future<bool> isLocationServiceEnabled() async =>
      isBroken ? throw UnsupportedError('no location') : isOn;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    calls.add('permission');
    return permission;
  }

  @override
  Future<bool> openLocationSettings() async {
    calls.add('location settings');
    return true;
  }

  @override
  Future<bool> openAppSettings() async {
    calls.add('app settings');
    return true;
  }
}
