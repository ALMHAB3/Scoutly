import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/visa/view_models/admin_visa_view_model.dart';
import 'package:scoutly/features/visa/view_models/visa_form_view_model.dart';
import 'package:scoutly/features/visa/view_models/visa_view_model.dart';

import 'fakes.dart';

void main() {
  group('the customer\'s visas', () {
    test('an application under review blocks a second one', () async {
      for (final (status, allowed) in [
        ('pending', false),
        ('submitted_to_ministry', false),
        ('approved', true),
        ('rejected', true),
      ]) {
        final visas = VisaViewModel(visas: FakeVisas([visa(status: status)]));
        final reading = visas.reload();
        expect(visas.canApply, isFalse, reason: 'still reading');
        await reading;
        expect(visas.canApply, allowed, reason: status);
      }
    });

    test('applying stays possible while the list cannot be read', () async {
      final fake = FakeVisas([visa()]);
      final visas = VisaViewModel(visas: fake);
      await visas.reload();
      fake.list = ApiResult.failure('offline');
      await visas.reload();
      expect(visas.error, 'offline');
      expect(visas.canApply, isTrue);
    });

    test('the approval document is known by its content', () async {
      final fake = FakeVisas()
        ..file = ApiResult.success(utf8.encode('%PDF-1.7 …'));
      final visas = VisaViewModel(visas: fake);
      final issued = visa(status: 'approved', docUrl: '/visa/3/document');
      final opening = visas.open(issued);
      expect(visas.isOpening(3), isTrue);
      expect((await opening).data?.isPdf, isTrue);
      expect(visas.isOpening(3), isFalse);
      expect(fake.calls, ['/visa/3/document']);

      fake.file = ApiResult.success(Uint8List.fromList([137, 80, 78, 71]));
      expect((await visas.open(issued)).data?.isPdf, isFalse);
      fake.file = ApiResult.failure('gone');
      expect((await visas.open(issued)).errorMessage, 'gone');
      fake.file = ApiResult.success(Uint8List(0));
      expect((await visas.open(issued)).data, isNull);
    });
  });

  group('the application form', () {
    VisaFormViewModel filled(FakeVisas fake) =>
        VisaFormViewModel(visas: fake, clock: () => DateTime(2026, 11, 30, 15))
          ..nationality = 'IT'
          ..residence = 'LY'
          ..born = DateTime(1990, 4, 12)
          ..arrival = DateTime(2027, 1, 20)
          ..expiry = DateTime(2027, 7, 20)
          ..visaType = 'work'
          ..referral = ' R-1 ';

    Future<ApiResult<Object>?> send(
      VisaFormViewModel form, {
      String name = 'Maria Rossi',
      String passport = 'ya 123 4567',
      String email = 'maria@example.com',
      String phone = '+39 333',
      String stay = ' 20 ',
    }) =>
        form.send(
          fullName: name,
          passportNumber: passport,
          email: email,
          phone: phone,
          stayDays: stay,
        );

    test('sends what was entered, countries by their English name', () async {
      final fake = FakeVisas();
      final form = filled(fake);
      final result = await send(form);
      expect(result?.isSuccess, isTrue);
      expect(form.isSending, isFalse);
      expect(fake.sent?.toJson(), {
        'full_name': 'Maria Rossi',
        'nationality': 'Italy',
        'residence': 'Libya',
        'date_of_birth': '1990-04-12',
        'passport_number': 'YA1234567',
        'passport_expiry': '2027-07-20',
        'email': 'maria@example.com',
        'phone': '+39 333',
        'arrival_date': '2027-01-20',
        'stay_days': 20,
        'purpose': null,
        'visa_type': 'work',
        'referral_reference': 'R-1',
      });
    });

    test('starts with the phone of the account, today and the usual visa', () {
      final form = VisaFormViewModel(
          visas: FakeVisas()..customerPhone = '091',
          clock: () => DateTime(2026, 11, 30, 15));
      expect(form.phone, '091');
      expect(form.today, DateTime(2026, 11, 30));
      expect(form.visaType, 'visit_single');
    });

    test('names what is missing only after trying to send', () async {
      final fake = FakeVisas();
      final form = VisaFormViewModel(visas: fake);
      expect([form.wasChecked, form.bornMissing, form.arrivalMissing],
          [false, false, false]);
      expect(form.expiryProblem, isNull);
      expect(await send(form), isNull);
      expect([form.wasChecked, form.bornMissing, form.arrivalMissing],
          [true, true, true]);
      expect(form.expiryProblem, ExpiryProblem.missing);
      expect(fake.sent, isNull);
    });

    test('the passport stays valid for six months after the arrival', () async {
      final fake = FakeVisas();
      final form = filled(fake)..expiry = DateTime(2027, 7, 19);
      expect(await send(form), isNull);
      expect(form.expiryProblem, ExpiryProblem.tooSoon);
      form.expiry = DateTime(2027, 7, 20);
      expect(form.expiryProblem, isNull);
      expect(await send(form), isNotNull);
    });

    test('is not sent with a wrong written field or without a nationality',
        () async {
      final fake = FakeVisas();
      expect(await send(filled(fake), name: ' '), isNull);
      expect(await send(filled(fake), passport: 'a!'), isNull);
      expect(await send(filled(fake), email: 'maria@'), isNull);
      expect(await send(filled(fake), phone: ''), isNull);
      expect(await send(filled(fake), stay: '366'), isNull);
      expect(await send(filled(fake)..nationality = null), isNull);
      expect(fake.sent, isNull);
      expect(VisaField.passportNumber.problem(''), VisaFieldProblem.missing);
      expect(
          VisaField.passportNumber.problem('A1 23'), VisaFieldProblem.invalid);
      expect(VisaField.passportNumber.problem('A1 23 4'), isNull);
      expect(VisaField.stayDays.problem(''), VisaFieldProblem.invalid);
      expect(VisaField.stayDays.problem('1'), isNull);
    });

    test('a refused application can be sent again', () async {
      final fake = FakeVisas()..answer = ApiResult.failure('refused');
      final form = filled(fake);
      expect((await send(form))?.errorMessage, 'refused');
      expect(form.isSending, isFalse);
      fake.answer = ApiResult.success(visa());
      expect((await send(form))?.data, isNotNull);
    });
  });

  group('the administrator\'s visas', () {
    test('goes to the ministry, then is approved with its document', () async {
      final fake = FakeVisas([visa(), visa(id: 4)]);
      final visas = AdminVisaViewModel(visas: fake);
      await visas.reload();
      fake.answer = ApiResult.success(
          visa(status: 'submitted_to_ministry', ministryRef: 'M-1'));
      final sending = visas.sendToMinistry(3, ' M-1 ');
      expect(visas.isBusy(3), isTrue);
      expect(visas.isBusy(4), isFalse);
      await sending;
      expect(visas.isBusy(3), isFalse);
      expect(visas.items!.map((v) => v.status),
          ['submitted_to_ministry', 'pending']);

      final document = XFile.fromData(Uint8List(1), path: 'visa.pdf');
      fake.answer = ApiResult.success(visa(status: 'approved'));
      await visas.approve(3, visaNumber: ' ', document: document);
      expect(fake.sentDocument, document);
      expect(visas.items!.first.isApproved, isTrue);
      expect(fake.calls, [
        'forAdmin',
        ('ministry', 3, 'M-1'),
        ('approve', 3, null),
      ]);
    });

    test('a refused decision changes nothing and is reported', () async {
      final fake = FakeVisas()..answer = ApiResult.failure('no');
      final visas = AdminVisaViewModel(visas: fake);
      await visas.reload();
      expect((await visas.reject(3, 'سبب')).errorMessage, 'no');
      expect(fake.calls.last, ('reject', 3, 'سبب'));
      expect(visas.items!.single.isPending, isTrue);
      expect(visas.isBusy(3), isFalse);
      await visas.sendToMinistry(3, ' ');
      expect(fake.calls.last, ('ministry', 3, null));
    });

    test('an approval file has to open and stay within 5 MB', () async {
      XFile file(String name, int size) =>
          XFile.fromData(Uint8List(size), path: name);
      XFile? next = file('large.pdf', 5 * 1024 * 1024 + 1);
      final approval = AdminVisaViewModel(
        visas: FakeVisas(),
        pickPdf: () async => next,
        pickImage: () => throw StateError('no gallery'),
      ).newApproval();

      await approval.choosePdf();
      expect(approval.problem, ApprovalFileProblem.tooLarge);
      expect(approval.file, isNull);
      next = file('visa.pdf', 5 * 1024 * 1024);
      await approval.choosePdf();
      expect(approval.problem, isNull);
      expect(approval.file?.name, 'visa.pdf');
      next = null;
      await approval.choosePdf();
      expect(approval.file?.name, 'visa.pdf', reason: 'nothing was chosen');
      await approval.chooseImage();
      expect(approval.problem, ApprovalFileProblem.unreadable);
      expect(approval.file, isNull);
    });
  });
}
