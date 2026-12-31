import 'dart:typed_data';

import 'package:dio/dio.dart' show FormData, Options, ResponseType;
import 'package:image_picker/image_picker.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_errors.dart';
import '../../../core/api/photo_part.dart';
import '../../../core/api/session.dart';
import '../../../core/data/account_repository.dart';
import '../../../core/services/api_result.dart';
import '../../../models/passport_profile.dart';
import '../../../models/travel_preferences.dart';
import '../../../models/user_model.dart';

/// The details of the account that is signed in.
class ProfileRepository {
  const ProfileRepository();

  static ApiClient get _api => ApiClient.instance;

  static const _passport = '/profile/passport';
  static const _preferences = '/preferences/travel';

  UserModel? get user => Session.instance.user;

  /// Reads the account again, for changes made elsewhere. A guest has none.
  Future<ApiResult<void>> readAccount() async {
    if (user == null) return ApiResult.success();
    return _api.send((_) async {
      final account = await const AccountRepository().read();
      // Who signed out meanwhile stays signed out.
      if (user?.id != account.id) return;
      Session.instance.user = account;
      await Session.instance.remember(account);
    });
  }

  /// Without a [username] the present one stays.
  Future<ApiResult<void>> update({
    required String name,
    required String phone,
    String? username,
    XFile? photo,
  }) =>
      _api.send((http) async {
        final answer = await http.post(
          '/profile',
          data: FormData.fromMap({
            'name': name,
            'phone': phone,
            '_method': 'PUT',
            if (username != null) 'username': username,
            if (photo != null) 'photo': await photoPart(photo),
          }),
        );
        Session.instance.user =
            UserModel.fromJson(answer.data['user'] as Map<String, dynamic>);
      });

  Future<ApiResult<void>> changePassword(
          {required String current, required String newPassword}) =>
      _api.send((http) => http.put('/profile/password', data: {
            'current_password': current,
            'password': newPassword,
            'password_confirmation': newPassword,
          }));

  Future<ApiResult<PassportProfile>> passport() => _api.request((http) async {
        final answer = await http.get(_passport);
        return PassportProfile.fromJson(
            Map<String, dynamic>.from(answer.data as Map));
      });

  Future<ApiResult<Uint8List>> passportPhoto() => _api.request((http) async {
        final answer = await http.get<List<int>>(
          '$_passport/image',
          options: Options(responseType: ResponseType.bytes),
        );
        final bytes = answer.data;
        if (bytes == null || bytes.isEmpty) {
          throw const UserFacingException('Passport image is unavailable.');
        }
        return Uint8List.fromList(bytes);
      });

  Future<ApiResult<PassportProfile>> savePassport(PassportProfile passport,
          {XFile? photo}) =>
      _api.request((http) async {
        final fullName = passport.fullName.trim();
        final dateOfBirth = passport.dateOfBirth.trim();
        final gender = passport.gender.trim().toUpperCase();
        final nationality = passport.nationality.trim();
        final passportNumber = passport.passportNumber.trim();
        final issuingCountry = passport.issuingCountry.trim().toUpperCase();
        final passportExpiry = passport.passportExpiry.trim();
        final answer = await http.put(
          _passport,
          data: FormData.fromMap({
            'full_name': fullName,
            'date_of_birth': dateOfBirth,
            'gender': gender,
            'nationality': nationality,
            'passport_number': passportNumber,
            'passport_issuing_country': issuingCountry,
            'passport_expiry': passportExpiry,
            if (photo != null)
              'passport_image': await photoPart(photo, name: 'passport'),
          }),
        );
        return PassportProfile(
          fullName: fullName,
          dateOfBirth: dateOfBirth,
          gender: gender,
          nationality: nationality,
          passportNumber: passportNumber,
          issuingCountry: issuingCountry,
          passportExpiry: passportExpiry,
          hasImage: (answer.data as Map)['has_image'] == true,
        );
      });

  Future<ApiResult<void>> deletePassport() =>
      _api.send((http) => http.delete(_passport));

  Future<ApiResult<TravelPreferences>> travelPreferences() => _api.request(
      (http) async => _preferencesOf((await http.get(_preferences)).data));

  Future<ApiResult<TravelPreferences>> saveTravelPreferences(
          TravelPreferences preferences) =>
      _api.request((http) async => _preferencesOf(
          (await http.put(_preferences, data: preferences.toJson())).data));

  static TravelPreferences _preferencesOf(Object? answer) {
    final data = answer as Map<String, dynamic>;
    return TravelPreferences.fromJson(
        (data['preferences'] ?? data) as Map<String, dynamic>);
  }
}
