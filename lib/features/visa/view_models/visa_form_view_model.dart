import '../../../core/constants/residence_countries.dart';
import '../../../core/constants/visa_countries.dart';
import '../../../core/constants/visa_types.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/visa_application.dart';
import '../data/visa_repository.dart';

enum VisaFieldProblem { missing, invalid }

/// The written fields of the form and what the server accepts for each.
enum VisaField {
  fullName,
  passportNumber,
  email,
  phone,
  stayDays;

  VisaFieldProblem? problem(String value) {
    final text = value.trim();
    if (this == stayDays) {
      final days = int.tryParse(text);
      return days == null || days < 1 || days > 365
          ? VisaFieldProblem.invalid
          : null;
    }
    if (text.isEmpty) return VisaFieldProblem.missing;
    final valid = switch (this) {
      passportNumber =>
        RegExp(r'^[A-Za-z0-9]{5,20}$').hasMatch(text.replaceAll(' ', '')),
      email => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text),
      _ => true,
    };
    return valid ? null : VisaFieldProblem.invalid;
  }
}

/// [tooSoon]: the passport ends within six months of the arrival.
enum ExpiryProblem { missing, tooSoon }

/// Fills and sends one visa application.
class VisaFormViewModel extends ViewModel {
  VisaFormViewModel({
    VisaRepository visas = const VisaRepository(),
    DateTime Function() clock = DateTime.now,
  })  : _visas = visas,
        _clock = clock;

  final VisaRepository _visas;
  final DateTime Function() _clock;

  String? _nationality;
  String? _residence;
  DateTime? _born;
  DateTime? _expiry;
  DateTime? _arrival;
  String _visaType = defaultVisaType;
  bool _checked = false;
  bool _sending = false;

  /// The number of the person who sent the customer, when there is one.
  String referral = '';

  String get phone => _visas.customerPhone ?? '';

  DateTime get today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  /// ISO code of a country, like [residence].
  String? get nationality => _nationality;
  set nationality(String? iso) => _change(() => _nationality = iso);

  String? get residence => _residence;
  set residence(String? iso) => _change(() => _residence = iso);

  DateTime? get born => _born;
  set born(DateTime? date) => _change(() => _born = date);

  DateTime? get expiry => _expiry;
  set expiry(DateTime? date) => _change(() => _expiry = date);

  DateTime? get arrival => _arrival;
  set arrival(DateTime? date) => _change(() => _arrival = date);

  String get visaType => _visaType;
  set visaType(String code) => _change(() => _visaType = code);

  void _change(void Function() change) {
    change();
    notifyListeners();
  }

  /// The customer tried to send; from then on mistakes are shown.
  bool get wasChecked => _checked;
  bool get bornMissing => _checked && _born == null;
  bool get arrivalMissing => _checked && _arrival == null;
  ExpiryProblem? get expiryProblem => _checked ? _checkExpiry() : null;
  bool get isSending => _sending;

  ExpiryProblem? _checkExpiry() {
    final expiry = _expiry;
    if (expiry == null) return ExpiryProblem.missing;
    final arrival = _arrival;
    if (arrival == null) return null;
    final earliest = DateTime(arrival.year, arrival.month + 6, arrival.day);
    return expiry.isBefore(earliest) ? ExpiryProblem.tooSoon : null;
  }

  /// The created application, or why the server refused it; null when the
  /// form still has mistakes.
  Future<ApiResult<VisaApplication>?> send({
    required String fullName,
    required String passportNumber,
    required String email,
    required String phone,
    required String stayDays,
  }) async {
    if (_sending) return null;
    final born = _born;
    final arrival = _arrival;
    _checked = true;
    _sending = _nationality != null &&
        born != null &&
        arrival != null &&
        _checkExpiry() == null &&
        VisaField.fullName.problem(fullName) == null &&
        VisaField.passportNumber.problem(passportNumber) == null &&
        VisaField.email.problem(email) == null &&
        VisaField.phone.problem(phone) == null &&
        VisaField.stayDays.problem(stayDays) == null;
    notifyListeners();
    if (!_sending) return null;
    final code = referral.trim();
    final result = await _visas.apply(VisaApplicationRequest(
      fullName: fullName,
      nationality: visaCountryByIso(_nationality)?.en ?? '',
      residence: residenceCountryByIso(_residence)?.en,
      dateOfBirth: born!,
      passportNumber: passportNumber.replaceAll(' ', ''),
      passportExpiry: _expiry!,
      email: email,
      phone: phone,
      arrivalDate: arrival!,
      stayDays: int.parse(stayDays.trim()),
      visaType: _visaType,
      referralReference: code.isEmpty ? null : code,
    ));
    _sending = false;
    notifyListeners();
    return result;
  }
}
