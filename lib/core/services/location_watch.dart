/// Notices that the customer turned the location on after a page needed it,
/// so that the page can look again without being asked.
///
/// A position that is not found although the location is on is no reason to
/// look again: the phone may then ask to improve the accuracy, and would ask
/// for ever.
class LocationWatch {
  LocationWatch(this._isAllowed);

  /// Whether the phone would tell where it is, without asking the customer.
  final Future<bool> Function() _isAllowed;
  bool _wasOff = false;

  /// Runs [find], which may ask the customer for the permission.
  Future<T> locate<T>(Future<T> Function() find) async {
    _wasOff = !await _isAllowed();
    final found = await find();
    _wasOff = false;
    return found;
  }

  /// Whether the location was off for the last [locate] and is on now.
  Future<bool> turnedOn() async => _wasOff && await _isAllowed();
}
