import '../../../core/mvvm/view_model.dart';
import '../../../models/travel_package_model.dart';
import '../data/trip_requests_repository.dart';

/// The form that asks for an offer.
class TripRequestViewModel extends ViewModel {
  TripRequestViewModel(
    this.offer, {
    TripRequestsRepository trips = const TripRequestsRepository(),
  }) : _trips = trips;

  final TravelPackage offer;
  final TripRequestsRepository _trips;

  static const maxTravelers = 20;

  DateTime? _start;
  int _travelers = 1;
  bool _checked = false;
  bool _sending = false;
  bool _sent = false;
  String? _error;

  /// Fills the phone field.
  String? get customerPhone => _trips.customerPhone;

  DateTime? get start => _start;
  set start(DateTime? value) {
    _start = value;
    notifyListeners();
  }

  int get travelers => _travelers;
  set travelers(int value) {
    _travelers = value;
    notifyListeners();
  }

  double get total => offer.totalPricePerPerson * _travelers;

  /// The customer tried to send without a date.
  bool get startMissing => _checked && _start == null;
  bool get isSending => _sending;
  bool get isSent => _sent;
  String? get error => _error;

  static bool isValidPhone(String phone) =>
      RegExp(r'^\+?[0-9 ()-]{6,32}$').hasMatch(phone.trim());

  Future<void> send({required String phone, required String note}) async {
    if (_sending) return;
    final start = _start;
    _checked = true;
    _error = null;
    _sending = start != null && isValidPhone(phone);
    notifyListeners();
    if (!_sending) return;
    final result = await _trips.send(
      offerId: offer.id,
      startDate: start!,
      travelers: _travelers,
      phone: phone.trim(),
      note: note.trim(),
    );
    _sending = false;
    _sent = result.isSuccess;
    _error = result.errorMessage;
    notifyListeners();
  }
}
