import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutly/features/profile/data/notification_settings_repository.dart';
import 'package:scoutly/features/profile/view_models/change_password_view_model.dart';
import 'package:scoutly/features/profile/view_models/edit_profile_view_model.dart';
import 'package:scoutly/features/profile/view_models/notification_settings_view_model.dart';
import 'package:scoutly/features/profile/view_models/passport_details_view_model.dart';
import 'package:scoutly/features/profile/view_models/profile_view_model.dart';
import 'package:scoutly/features/profile/view_models/travel_preferences_view_model.dart';
import 'package:scoutly/models/notification_setting.dart';
import 'package:scoutly/models/passport_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/fakes.dart';
import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeProfileRepository profile;
  setUp(() => profile = FakeProfileRepository());

  group('the account page', () {
    test('requests and the passport belong to customers only', () {
      final page = ProfileViewModel(profile: profile);
      for (final (role, customer, dashboard) in [
        ('customer', true, null),
        ('admin', false, AccountDashboard.admin),
        ('partner', false, AccountDashboard.partner),
      ]) {
        profile.user = account(role: role);
        expect((page.isCustomer, page.dashboard), (customer, dashboard),
            reason: role);
      }
      profile.user = null;
      expect((page.isCustomer, page.dashboard), (false, null));
    });

    test('it shows what was just changed, and signs out', () async {
      final auth = FakeAuthRepository();
      final page = ProfileViewModel(profile: profile, auth: auth);
      var changes = 0;
      page.addListener(() => changes++);
      page.showChanges();
      expect(changes, 1);
      await page.signOut();
      expect(auth.calls, ['signOut']);
    });
  });

  test('a pull reads the account again', () async {
    final page = ProfileViewModel(profile: profile);
    var changes = 0;
    page.addListener(() => changes++);
    expect(await page.refresh(), isTrue);
    expect(profile.calls, ['account']);
    expect(changes, 1);
    profile.fails = true;
    expect(await page.refresh(), isFalse);
    expect(page.user, isNotNull);
  });

  group('personal data', () {
    test('a name, a phone and a chosen user name are needed', () {
      final form = EditProfileViewModel(profile: profile);
      for (final (field, value, problem) in [
        (ProfileField.name, ' a ', ProfileFieldProblem.invalid),
        (ProfileField.name, 'Al', null),
        (ProfileField.username, '', null),
        (ProfileField.username, '1x', ProfileFieldProblem.invalid),
        (ProfileField.username, ' Ali_99 ', null),
        (ProfileField.phone, ' ', ProfileFieldProblem.missing),
        (ProfileField.phone, '12', ProfileFieldProblem.invalid),
        (ProfileField.phone, '+218 91 234 5678', null),
      ]) {
        expect(form.problem(field, value), problem, reason: '$field $value');
      }
      profile.user = account(username: 'ali_99');
      expect(
          form.problem(ProfileField.username, ''), ProfileFieldProblem.missing,
          reason: 'a user name cannot be given back');
    });

    test('only a changed user name is sent', () async {
      profile.user = account(username: 'ali_99');
      final form = EditProfileViewModel(profile: profile);
      Future<void> save(String username) => form.save(
          name: ' Ali Salem ', username: username, phone: ' 0912345678 ');
      await save(' Ali_99 ');
      form.photo = XFile('me.png', name: 'me.png');
      await save('Ali_2');
      expect(profile.calls, [
        'update Ali Salem 0912345678 null null',
        'update Ali Salem 0912345678 ali_2 me.png',
      ]);
      expect(form.isSaving, isFalse);
    });

    test('nothing is sent with a mistake or twice', () async {
      final form = EditProfileViewModel(profile: profile);
      expect(
          await form.save(name: '', username: '', phone: '0912345678'), isNull);
      final first = form.save(name: 'Ali', username: '', phone: '0912345678');
      expect(form.isSaving, isTrue);
      expect(await form.save(name: 'Ali', username: '', phone: '0912345678'),
          isNull);
      profile.fails = true;
      expect((await first)?.isSuccess, isTrue);
      expect(profile.calls, hasLength(1));
      final refused =
          await form.save(name: 'Ali', username: '', phone: '0912345678');
      expect(refused?.errorMessage, 'refused');
    });
  });

  group('the password', () {
    test('the three fields are checked', () {
      for (final (field, value, problem) in [
        (PasswordField.current, '', PasswordProblem.missing),
        (PasswordField.current, 'x', null),
        (PasswordField.replacement, '', PasswordProblem.missing),
        (PasswordField.replacement, 'short', PasswordProblem.tooShort),
        (PasswordField.replacement, 'long-enough', null),
        (PasswordField.confirmation, '', PasswordProblem.missing),
        (PasswordField.confirmation, 'other', PasswordProblem.different),
        (PasswordField.confirmation, 'long-enough', null),
      ]) {
        expect(field.problem(value, replacement: 'long-enough'), problem,
            reason: '$field "$value"');
      }
    });

    test('it is changed once everything is right', () async {
      final form = ChangePasswordViewModel(profile: profile);
      expect(
          await form.change(
              current: 'old', replacement: 'long-enough', confirmation: 'x'),
          isNull);
      expect(profile.calls, isEmpty);
      final result = await form.change(
          current: 'old',
          replacement: 'long-enough',
          confirmation: 'long-enough');
      expect(result?.isSuccess, isTrue);
      expect(profile.calls, ['changePassword old long-enough']);
      expect(form.isSaving, isFalse);
    });
  });

  group('the passport', () {
    PassportDetailsViewModel open({Future<XFile?> Function()? pick}) =>
        PassportDetailsViewModel(
          profile: profile,
          pickImage: pick ?? () async => null,
          clock: () => DateTime(2027, 1, 5, 14),
        );
    Future<PassportSave?> save(PassportDetailsViewModel form,
            {String fullName = ' Ali Salem ',
            String born = '1990-04-12',
            String nationality = 'Libyan',
            String number = ' ya123456 ',
            String issuer = 'ly',
            String expiry = '2031-01-01'}) =>
        form.save(
          fullName: fullName,
          dateOfBirth: born,
          nationality: nationality,
          number: number,
          issuingCountry: issuer,
          expiry: expiry,
        );

    test('the stored one fills the form, with its photo', () async {
      final form = open();
      expect(form.isLoading, isTrue);
      expect(await form.load(), storedPassport);
      await pumpEventQueue();
      expect((form.isLoading, form.isStored, form.hasStoredPhoto, form.gender),
          (false, true, true, 'M'));
      expect(form.photo, [1]);
    });

    test('it does not write over what the customer typed meanwhile', () async {
      final form = open()..edited();
      expect(await form.load(), isNull);
      expect(form.isStored, isTrue);
      expect(form.gender, isEmpty);
    });

    test('without an answer it says so', () async {
      profile.fails = true;
      final form = open();
      expect(await form.load(), isNull);
      expect((form.isLoading, form.loadFailed, form.isStored),
          (false, true, false));
    });

    test('an account without one starts with an empty form', () async {
      profile.passportAnswer = const PassportProfile.empty();
      final form = open();
      await form.load();
      expect((form.isStored, form.hasStoredPhoto, form.photo),
          (false, false, null));
      expect(profile.calls, ['passport']);
    });

    test('every detail is needed and must make sense', () async {
      final form = open();
      expect(await save(form), PassportSave.invalid, reason: 'no gender');
      form.gender = 'F';
      for (final wrong in [
        () => save(form, fullName: ''),
        () => save(form, fullName: 'Ali 2'),
        () => save(form, born: ''),
        () => save(form, born: '2027-01-06'),
        () => save(form, nationality: 'L'),
        () => save(form, number: 'YA 1'),
        () => save(form, issuer: 'LBY'),
        () => save(form, expiry: '2027-01-05'),
        () => save(form, expiry: 'x'),
      ]) {
        expect(await wrong(), PassportSave.invalid);
      }
      expect(profile.calls, isEmpty);
      expect(await save(form), PassportSave.saved);
      final sent = profile.savedPassport!;
      expect((
        sent.fullName,
        sent.passportNumber,
        sent.issuingCountry,
        sent.gender
      ), (
        'Ali Salem',
        'YA123456',
        'LY',
        'F'
      ));
    });

    test('the chosen photo is sent and becomes the stored one', () async {
      Future<XFile?> Function() pick = () async => null;
      final form = open(pick: () => pick())..gender = 'M';
      expect(await form.choosePhoto(), isNull);
      pick = () async => XFile.fromData(Uint8List(5 * 1024 * 1024 + 1));
      expect(await form.choosePhoto(), PhotoProblem.tooLarge);
      pick = () => Future.error('no access');
      expect(await form.choosePhoto(), PhotoProblem.failed);
      expect(form.photo, isNull);
      pick = () async => XFile.fromData(Uint8List.fromList([9]), name: 'p.png');
      expect(await form.choosePhoto(), isNull);
      expect(form.hasNewPhoto, isTrue);
      expect(form.photo, [9]);
      expect(await save(form), PassportSave.saved);
      expect(form.hasNewPhoto, isFalse);
      expect(form.photo, [9]);
      expect(form.isStored, isTrue);
    });

    test('a refusal keeps the form', () async {
      final form = open()..gender = 'M';
      profile.fails = true;
      expect(await save(form), PassportSave.failed);
      expect((form.isSaving, form.isStored, form.gender), (false, false, 'M'));
    });

    test('deleting it empties the form', () async {
      final form = open();
      await form.load();
      await pumpEventQueue();
      profile.fails = true;
      expect(await form.delete(), isFalse);
      expect(form.isStored, isTrue);
      profile.fails = false;
      expect(await form.delete(), isTrue);
      expect((form.isStored, form.hasStoredPhoto, form.photo, form.gender),
          (false, false, null, ''));
    });
  });

  group('travel preferences', () {
    test('they are read, changed and saved', () async {
      final form = TravelPreferencesViewModel(profile: profile);
      expect(form.isLoading, isTrue);
      expect(await form.load(), isTrue);
      expect((form.isLoading, form.preferences.travelers), (false, 3));
      form.preferences = form.preferences.copyWith(travelers: 4);
      final result = await form.save(destination: ' Sabha ');
      expect(result?.isSuccess, isTrue);
      expect(profile.savedPreferences?.travelers, 4);
      expect(form.preferences.preferredDestination, 'Sabha');
    });

    test('a failed reading can be tried again', () async {
      profile.fails = true;
      final form = TravelPreferencesViewModel(profile: profile);
      expect(await form.load(), isFalse);
      expect((form.isLoading, form.loadFailed), (false, true));
      profile.fails = false;
      final again = form.load();
      expect(form.isLoading, isTrue);
      expect(await again, isTrue);
      expect(form.loadFailed, isFalse);
    });
  });

  group('notification settings', () {
    test('what was never chosen has its usual value', () async {
      final settings = NotificationSettingsViewModel(
          settings: FakeNotificationSettings(
              {NotificationSetting.promotions: false}));
      await settings.load();
      expect([
        for (final setting in NotificationSetting.values)
          settings.isOn(setting),
      ], [
        true,
        false,
        true,
        false
      ]);
    });

    test('a change shows at once and is kept', () async {
      final repository = FakeNotificationSettings();
      final settings = NotificationSettingsViewModel(settings: repository);
      settings.turn(NotificationSetting.trips, false);
      expect(settings.isOn(NotificationSetting.trips), isFalse);
      expect(repository.saved, [(NotificationSetting.trips, false)]);
    });

    test('they are stored under the names the server knows', () async {
      SharedPreferences.setMockInitialValues({'notif_general': true});
      const repository = NotificationSettingsRepository();
      expect(await repository.read(), {NotificationSetting.general: true});
      await repository.save(NotificationSetting.assistant, false);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('notif_zen'), isFalse);
    });
  });
}
