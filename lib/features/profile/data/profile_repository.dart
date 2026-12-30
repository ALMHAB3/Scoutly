import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/passport_profile.dart';
import '../../../models/travel_preferences.dart';
import '../../../models/user_model.dart';

/// The details of the account that is signed in.
class ProfileRepository {
  const ProfileRepository();

  static ApiService get _api => ApiService.instance;

  UserModel? get user => _api.currentUser;

  /// Without a [username] the present one stays.
  Future<ApiResult<void>> update({
    required String name,
    required String phone,
    String? username,
    XFile? photo,
  }) =>
      _api.updateProfile(
          name: name, phone: phone, username: username, photo: photo);

  Future<ApiResult<void>> changePassword(
          {required String current, required String newPassword}) =>
      _api.changePassword(current: current, newPass: newPassword);

  Future<ApiResult<PassportProfile>> passport() => _api.getPassportProfile();

  Future<ApiResult<Uint8List>> passportPhoto() => _api.getPassportImage();

  Future<ApiResult<PassportProfile>> savePassport(PassportProfile passport,
          {XFile? photo}) =>
      _api.savePassportProfile(
        fullName: passport.fullName,
        dateOfBirth: passport.dateOfBirth,
        gender: passport.gender,
        nationality: passport.nationality,
        passportNumber: passport.passportNumber,
        issuingCountry: passport.issuingCountry,
        passportExpiry: passport.passportExpiry,
        passportPhoto: photo,
      );

  Future<ApiResult<void>> deletePassport() => _api.deletePassportProfile();

  Future<ApiResult<TravelPreferences>> travelPreferences() =>
      _api.getTravelPreferences();

  Future<ApiResult<TravelPreferences>> saveTravelPreferences(
          TravelPreferences preferences) =>
      _api.saveTravelPreferences(preferences);
}
