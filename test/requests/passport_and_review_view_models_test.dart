import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/requests/view_models/admin_requests_view_models.dart';
import 'package:scoutly/features/requests/view_models/passport_form_view_model.dart';
import 'package:scoutly/features/requests/view_models/passport_view_model.dart';

import 'fakes.dart';

void main() {
  late FakePassports passports;
  setUp(() => passports = FakePassports());

  group('the passport of the account', () {
    late PassportViewModel page;
    setUp(() => page = PassportViewModel(passports: passports));

    test('can be sent once it is known that none is waiting', () async {
      expect(page.canSend, isFalse, reason: 'not loaded yet');
      passports.list = ApiResult.success([]);
      await page.reload();
      expect(page.canSend, isTrue);
      expect(page.latest, isNull);
      passports.list = ApiResult.success([
        passport(id: 4, status: 'rejected'),
        passport(status: 'approved'),
      ]);
      await page.reload();
      expect(page.latest?.id, 4);
      expect(page.canSend, isTrue);
    });

    test('is not sent while one waits or the list failed', () async {
      await page.reload();
      expect(page.canSend, isFalse);
      passports.list = ApiResult.success([]);
      await page.reload();
      passports.list = ApiResult.failure('No connection');
      await page.reload();
      expect(page.canSend, isFalse);
    });
  });

  group('the passport form', () {
    Future<bool> send(PassportFormViewModel form, {String number = 'AB999'}) =>
        form.send(fullName: ' سالم ', nationality: 'ليبيا', number: number);

    test('starts with what was sent before', () {
      final form = PassportFormViewModel(
          previous: passport(status: 'rejected'), passports: passports);
      expect(form.fullName, 'سالم');
      expect(form.nationality, 'ليبيا');
      expect(form.number, 'AB123');
      expect(form.born, DateTime(1990, 4, 12));
      expect(form.expiry, DateTime(2030));
      expect(PassportFormViewModel(passports: passports).fullName, 'سالم',
          reason: 'the name of the account');
    });

    test('names what is wrong with a field', () {
      const field = PassportField.number;
      expect(field.problem('AB1'), isNull);
      expect(field.problem('  '), FieldProblem.missing);
      expect(field.problem('A' * 31), FieldProblem.tooLong);
      expect(PassportField.nationality.problem('A' * 100), isNull);
      expect(PassportField.fullName.problem('A' * 256), FieldProblem.tooLong);
    });

    test('is not sent while something is missing', () async {
      final form = PassportFormViewModel(passports: passports);
      expect(form.bornMissing, isFalse, reason: 'not before trying');
      expect(await send(form), isFalse);
      expect(form.bornMissing, isTrue);
      expect(form.expiryMissing, isTrue);
      form
        ..born = DateTime(1990, 4, 12)
        ..expiry = DateTime(2030);
      expect(form.bornMissing || form.expiryMissing, isFalse);
      expect(await send(form, number: ' '), isFalse);
      expect(passports.calls, isEmpty);
    });

    test('is sent with its photo', () async {
      final form = PassportFormViewModel(
        previous: passport(status: 'rejected'),
        passports: passports,
        pickImage: () async => XFile('/photo.jpg'),
      );
      await form.choosePhoto();
      expect(form.hasPhoto, isTrue);
      expect(await send(form), isTrue);
      expect(passports.calls, [('سالم', 'ليبيا', 'AB999', '/photo.jpg')]);
    });

    test('a photo that cannot be read or was not chosen changes nothing',
        () async {
      XFile? Function() pick = () => throw StateError('denied');
      final form = PassportFormViewModel(
          passports: passports, pickImage: () async => pick());
      await form.choosePhoto();
      expect(form.photoFailed, isTrue);
      expect(form.hasPhoto, isFalse);
      pick = () => null;
      await form.choosePhoto();
      expect(form.hasPhoto, isFalse);
    });

    test('says why it was refused and can be sent again', () async {
      passports.sent = ApiResult.failure('Already waiting');
      final form = PassportFormViewModel(
          previous: passport(status: 'rejected'), passports: passports);
      expect(await send(form), isFalse);
      expect(form.error, 'Already waiting');
      expect(form.isSending, isFalse);
    });
  });

  group('the administrator', () {
    test('decides on a trip and sees the new list', () async {
      final trips = FakeTrips();
      final page = AdminTripRequestsViewModel(trips: trips);
      final review = page.review(7, approve: false, note: 'لا مقاعد');
      expect(page.isReviewing(7), isTrue);
      expect(page.isReviewing(8), isFalse);
      expect((await review).isSuccess, isTrue);
      expect(page.isReviewing(7), isFalse);
      await pumpEventQueue();
      expect(trips.calls, [('review', 7, false, 'لا مقاعد'), 'forAdmin']);
    });

    test('sees the new list also when someone else decided first', () async {
      final trips = FakeTrips()..reviewed = ApiResult.failure('Reviewed');
      final page = AdminTripRequestsViewModel(trips: trips);
      expect((await page.review(7, approve: true)).errorMessage, 'Reviewed');
      await pumpEventQueue();
      expect(trips.calls.last, 'forAdmin');
    });

    test('decides on a passport and opens its photo', () async {
      final page = AdminPassportRequestsViewModel(passports: passports);
      await page.reload();
      expect(page.items?.single.id, 3);
      expect((await page.photo(3)).data, [3]);
      await page.review(3, approve: true);
      expect(passports.calls, [('review', 3, true, null)]);
    });
  });
}
