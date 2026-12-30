import 'package:image_picker/image_picker.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../models/customer_request.dart';
import '../data/passport_requests_repository.dart';

enum FieldProblem { missing, tooLong }

/// The written fields of a passport and what the server accepts for each.
enum PassportField {
  fullName(255),
  nationality(100),
  number(30);

  const PassportField(this.maxLength);

  final int maxLength;

  FieldProblem? problem(String value) {
    final length = value.trim().length;
    if (length == 0) return FieldProblem.missing;
    return length > maxLength ? FieldProblem.tooLong : null;
  }
}

/// Sends a passport to the administrator.
class PassportFormViewModel extends ViewModel {
  PassportFormViewModel({
    PassportRequest? previous,
    PassportRequestsRepository passports = const PassportRequestsRepository(),
    Future<XFile?> Function() pickImage = _pickFromGallery,
  })  : _previous = previous,
        _passports = passports,
        _pickImage = pickImage,
        _born = previous?.dateOfBirth,
        _expiry = previous?.passportExpiry;

  /// Fills the form, so a rejected passport only needs its mistake corrected.
  final PassportRequest? _previous;
  final PassportRequestsRepository _passports;
  final Future<XFile?> Function() _pickImage;

  DateTime? _born;
  DateTime? _expiry;
  XFile? _photo;
  bool _photoFailed = false;
  bool _checked = false;
  bool _sending = false;
  String? _error;

  String? get fullName => _previous?.fullName ?? _passports.customerName;
  String? get nationality => _previous?.nationality;
  String? get number => _previous?.passportNumber;

  /// Why the previous passport was rejected.
  String get rejectedBecause => _previous?.reviewNote ?? '';

  DateTime? get born => _born;
  set born(DateTime? value) {
    _born = value;
    notifyListeners();
  }

  DateTime? get expiry => _expiry;
  set expiry(DateTime? value) {
    _expiry = value;
    notifyListeners();
  }

  /// The customer tried to send without these.
  bool get bornMissing => _checked && _born == null;
  bool get expiryMissing => _checked && _expiry == null;

  bool get hasPhoto => _photo != null;
  bool get photoFailed => _photoFailed;
  bool get isSending => _sending;
  String? get error => _error;

  static Future<XFile?> _pickFromGallery() => ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 85,
      );

  Future<void> choosePhoto() async {
    try {
      final photo = await _pickImage();
      if (photo == null) return;
      _photo = photo;
      _photoFailed = false;
    } catch (_) {
      _photoFailed = true;
    }
    notifyListeners();
  }

  /// True once the passport was stored.
  Future<bool> send({
    required String fullName,
    required String nationality,
    required String number,
  }) async {
    if (_sending) return false;
    final born = _born;
    final expiry = _expiry;
    _checked = true;
    _error = null;
    _photoFailed = false;
    _sending = born != null &&
        expiry != null &&
        PassportField.fullName.problem(fullName) == null &&
        PassportField.nationality.problem(nationality) == null &&
        PassportField.number.problem(number) == null;
    notifyListeners();
    if (!_sending) return false;
    final result = await _passports.send(
      fullName: fullName.trim(),
      nationality: nationality.trim(),
      passportNumber: number.trim(),
      dateOfBirth: born!,
      passportExpiry: expiry!,
      photo: _photo,
    );
    // The form closes after a success, so its button stays busy until then.
    if (result.isSuccess) return true;
    _sending = false;
    _error = result.errorMessage;
    notifyListeners();
    return false;
  }
}
