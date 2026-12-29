import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../models/passport_profile.dart';
import '../data/profile_repository.dart';

enum PhotoProblem { tooLarge, failed }

enum PassportSave { invalid, failed, saved }

/// The passport that is kept with the account.
class PassportDetailsViewModel extends ViewModel {
  PassportDetailsViewModel({
    ProfileRepository profile = const ProfileRepository(),
    Future<XFile?> Function() pickImage = _pickFromGallery,
    DateTime Function() clock = DateTime.now,
  })  : _profile = profile,
        _pickImage = pickImage,
        _clock = clock;

  /// What the server accepts.
  static const _maxPhotoBytes = 5 * 1024 * 1024;
  static const _genders = {'M', 'F', 'X'};

  final ProfileRepository _profile;
  final Future<XFile?> Function() _pickImage;
  final DateTime Function() _clock;

  Uint8List? _storedPhoto;
  XFile? _newPhoto;
  Uint8List? _newPhotoBytes;
  bool _edited = false;

  bool get isLoading => _loading;
  bool _loading = true;

  bool get loadFailed => _loadFailed;
  bool _loadFailed = false;

  bool get isSaving => _saving;
  bool _saving = false;

  /// The account has a passport.
  bool get isStored => _stored;
  bool _stored = false;

  bool get hasStoredPhoto => _hasStoredPhoto;
  bool _hasStoredPhoto = false;

  bool get hasNewPhoto => _newPhoto != null;

  /// The chosen photo, else the stored one once it was read.
  Uint8List? get photo => _newPhotoBytes ?? _storedPhoto;

  /// M, F or X; empty until one is chosen.
  String get gender => _gender;
  String _gender = '';
  set gender(String gender) {
    _gender = gender;
    _edited = true;
    notifyListeners();
  }

  DateTime get today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  static Future<XFile?> _pickFromGallery() =>
      ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88);

  /// The customer changed a field, so a late answer must not overwrite it.
  void edited() => _edited = true;

  /// The stored passport when it should fill the form.
  Future<PassportProfile?> load() async {
    final passport = (await _profile.passport()).data;
    _loading = false;
    _loadFailed = passport == null;
    if (passport == null) {
      notifyListeners();
      return null;
    }
    final fill = !_edited;
    if (fill) _gender = passport.gender;
    _stored = passport.passportNumber.isNotEmpty;
    _hasStoredPhoto = passport.hasImage;
    notifyListeners();
    if (_hasStoredPhoto) _loadPhoto();
    return fill ? passport : null;
  }

  Future<void> _loadPhoto() async {
    final photo = (await _profile.passportPhoto()).data;
    // The passport may have been deleted or given another photo meanwhile.
    if (!_hasStoredPhoto || _storedPhoto != null) return;
    _storedPhoto = photo;
    notifyListeners();
  }

  Future<PhotoProblem?> choosePhoto() async {
    try {
      final photo = await _pickImage();
      if (photo == null) return null;
      final bytes = await photo.readAsBytes();
      if (bytes.isEmpty || bytes.length > _maxPhotoBytes) {
        return PhotoProblem.tooLarge;
      }
      _newPhoto = photo;
      _newPhotoBytes = bytes;
      notifyListeners();
      return null;
    } catch (_) {
      return PhotoProblem.failed;
    }
  }

  /// Null when a saving is still running. The dates are ISO dates.
  Future<PassportSave?> save({
    required String fullName,
    required String dateOfBirth,
    required String nationality,
    required String number,
    required String issuingCountry,
    required String expiry,
  }) async {
    if (_saving) return null;
    final passport = PassportProfile(
      fullName: fullName.trim(),
      dateOfBirth: dateOfBirth.trim(),
      gender: _gender,
      nationality: nationality.trim(),
      passportNumber: number.trim().toUpperCase(),
      issuingCountry: issuingCountry.trim().toUpperCase(),
      passportExpiry: expiry.trim(),
      hasImage: _hasStoredPhoto,
    );
    if (!_isValid(passport)) return PassportSave.invalid;
    _saving = true;
    notifyListeners();
    final result = await _profile.savePassport(passport, photo: _newPhoto);
    _saving = false;
    if (result.isSuccess) {
      _stored = true;
      _hasStoredPhoto = result.data?.hasImage ?? _hasStoredPhoto;
      _storedPhoto = photo;
      _forgetNewPhoto();
      _loadFailed = false;
      _edited = false;
    }
    notifyListeners();
    return result.isSuccess ? PassportSave.saved : PassportSave.failed;
  }

  /// True once the account has no passport any more.
  Future<bool> delete() async {
    if (_saving) return false;
    _saving = true;
    notifyListeners();
    final result = await _profile.deletePassport();
    _saving = false;
    if (result.isSuccess) {
      _gender = '';
      _stored = false;
      _hasStoredPhoto = false;
      _storedPhoto = null;
      _forgetNewPhoto();
      _loadFailed = false;
      _edited = false;
    }
    notifyListeners();
    return result.isSuccess;
  }

  void _forgetNewPhoto() {
    _newPhoto = null;
    _newPhotoBytes = null;
  }

  bool _isValid(PassportProfile passport) {
    final born = DateTime.tryParse(passport.dateOfBirth);
    final expiry = DateTime.tryParse(passport.passportExpiry);
    return RegExp(r"^[\p{L}][\p{L} .'-]{0,119}$", unicode: true)
            .hasMatch(passport.fullName) &&
        born != null &&
        !born.isAfter(today) &&
        _genders.contains(passport.gender) &&
        RegExp(r"^[\p{L}][\p{L} .'-]{1,59}$", unicode: true)
            .hasMatch(passport.nationality) &&
        RegExp(r'^[A-Za-z0-9]{5,20}$').hasMatch(passport.passportNumber) &&
        RegExp(r'^[A-Za-z]{2}$').hasMatch(passport.issuingCountry) &&
        expiry != null &&
        expiry.isAfter(today);
  }
}
