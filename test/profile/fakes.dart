import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/profile/data/notification_settings_repository.dart';
import 'package:scoutly/features/profile/data/profile_repository.dart';
import 'package:scoutly/models/notification_setting.dart';
import 'package:scoutly/models/passport_profile.dart';
import 'package:scoutly/models/travel_preferences.dart';
import 'package:scoutly/models/user_model.dart';

UserModel account({String? username, String role = 'customer'}) => UserModel(
      id: 7,
      name: 'Ali',
      email: 'ali@example.com',
      phone: '0912345678',
      username: username,
      role: role,
      partnerId: 1,
    );

const storedPassport = PassportProfile(
  fullName: 'Ali Salem',
  dateOfBirth: '1990-04-12',
  gender: 'M',
  nationality: 'Libyan',
  passportNumber: 'YA123456',
  issuingCountry: 'LY',
  passportExpiry: '2031-01-01',
  hasImage: true,
);

class FakeProfileRepository implements ProfileRepository {
  bool fails = false;
  PassportProfile passportAnswer = storedPassport;
  TravelPreferences preferences = const TravelPreferences(travelers: 3);
  PassportProfile? savedPassport;
  TravelPreferences? savedPreferences;
  final calls = <String>[];

  @override
  UserModel? user = account();

  Future<ApiResult<T>> _answer<T>(String call, T data) async {
    calls.add(call);
    return fails ? ApiResult.failure('refused') : ApiResult.success(data);
  }

  @override
  Future<ApiResult<void>> readAccount() => _answer('account', null);

  @override
  Future<ApiResult<void>> update({
    required String name,
    required String phone,
    String? username,
    XFile? photo,
  }) =>
      _answer('update $name $phone $username ${photo?.name}', null);

  @override
  Future<ApiResult<void>> changePassword(
          {required String current, required String newPassword}) =>
      _answer('changePassword $current $newPassword', null);

  @override
  Future<ApiResult<PassportProfile>> passport() =>
      _answer('passport', passportAnswer);

  @override
  Future<ApiResult<Uint8List>> passportPhoto() =>
      _answer('passportPhoto', Uint8List.fromList([1]));

  @override
  Future<ApiResult<PassportProfile>> savePassport(PassportProfile passport,
      {XFile? photo}) {
    savedPassport = passport;
    return _answer('savePassport ${photo?.name}', passport);
  }

  @override
  Future<ApiResult<void>> deletePassport() => _answer('deletePassport', null);

  @override
  Future<ApiResult<TravelPreferences>> travelPreferences() =>
      _answer('travelPreferences', preferences);

  @override
  Future<ApiResult<TravelPreferences>> saveTravelPreferences(
      TravelPreferences preferences) {
    savedPreferences = preferences;
    return _answer('saveTravelPreferences', preferences);
  }
}

class FakeNotificationSettings implements NotificationSettingsRepository {
  FakeNotificationSettings([this.stored = const {}]);

  final Map<NotificationSetting, bool> stored;
  final saved = <(NotificationSetting, bool)>[];

  @override
  Future<Map<NotificationSetting, bool>> read() async => stored;

  @override
  Future<void> save(NotificationSetting setting, bool on) async =>
      saved.add((setting, on));
}
