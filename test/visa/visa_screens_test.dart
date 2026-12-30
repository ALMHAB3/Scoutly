import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/visa/view_models/admin_visa_view_model.dart';
import 'package:scoutly/features/visa/view_models/visa_form_view_model.dart';
import 'package:scoutly/features/visa/view_models/visa_view_model.dart';
import 'package:scoutly/features/visa/views/admin_visa_screen.dart';
import 'package:scoutly/features/visa/views/visa_apply_screen.dart';
import 'package:scoutly/features/visa/views/visa_screen.dart';
import 'package:scoutly/features/visa/views/widgets/visa_application_card.dart';
import 'package:scoutly/l10n/app_localizations.dart';

import '../downloads.dart';
import 'fakes.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

Widget _app(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

void main() {
  for (final (name, bytes, failure) in [
    ('image', _png, false),
    ('unavailable document', Uint8List(0), true),
  ]) {
    testWidgets('opens the approval document through the API: $name',
        (tester) async {
      final fake = FakeVisas()
        ..file = failure
            ? ApiResult.failure('Not available')
            : ApiResult.success(bytes);
      await tester.pumpWidget(_app(Scaffold(
        body: SingleChildScrollView(
          child: VisaApplicationCard(
            application: visa(
              status: 'approved',
              docUrl: '/visa/applications/3/document',
              docName: 'visa.png',
            ),
            visas: VisaViewModel(visas: fake),
          ),
        ),
      )));
      await tester.tap(find.byKey(const ValueKey('visa-open-approval-doc')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(fake.calls, ['/visa/applications/3/document']);
      expect(find.byKey(const ValueKey('visa-document-image')),
          failure ? findsNothing : findsOneWidget);
      expect(
          find.text('Not available'), failure ? findsOneWidget : findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('a PDF approval is downloaded', (tester) async {
    final phone = FakePhone();
    await tester.pumpWidget(_app(Scaffold(
      body: SingleChildScrollView(
        child: VisaApplicationCard(
          application: visa(
            status: 'approved',
            docUrl: '/visa/applications/3/document',
            docName: 'visa.pdf',
          ),
          visas: VisaViewModel(
              visas: FakeVisas()
                ..file = ApiResult.success(utf8.encode('%PDF-1.7 …'))),
        ),
      ),
    )));
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(phone.downloads, [(name: 'visa.pdf', start: '%PDF-')]);
    expect(find.textContaining('Downloads folder'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('approved visa shows the visa number and the SIM code',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(VisaScreen(
      create: () => VisaViewModel(
        visas: FakeVisas(
            [visa(status: 'approved', code: 'SIM-ABCD-EFGH-JKLM-NPQR')]),
      ),
    )));
    await tester.pumpAndSettle();

    expect(find.text('Approved'), findsOneWidget);
    expect(find.textContaining('LY-EV-2026-ABC123'), findsOneWidget);
    expect(find.text('SIM-ABCD-EFGH-JKLM-NPQR'), findsOneWidget);
    expect(find.text('20 GB internet + 100 local minutes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a pending application blocks a second one; Arabic renders',
      (tester) async {
    await tester.pumpWidget(_app(
      VisaScreen(create: () => VisaViewModel(visas: FakeVisas())),
      locale: const Locale('ar'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('قيد المراجعة'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('visa-apply')));
    await tester.pumpAndSettle();
    expect(find.byType(VisaApplyScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('application form validates and submits the request',
      (tester) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fake = FakeVisas();
    await tester.pumpWidget(_app(VisaApplyScreen(
      create: () =>
          VisaFormViewModel(visas: fake, clock: () => DateTime(2026, 11, 30)),
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('visa-submit')));
    await tester.pumpAndSettle();
    expect(fake.sent, isNull);
    expect(find.text('Required'), findsWidgets);

    await tester.enterText(
        find.byKey(const ValueKey('visa-name')), 'Maria Rossi');
    final natField = find.byKey(const ValueKey('visa-nationality'));
    await tester.ensureVisible(natField);
    await tester.pumpAndSettle();
    await tester.tap(natField);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('visa-nationality-search')),
      'italy',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('visa-country-IT')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('visa-passport')), 'ya1234567');
    await tester.enterText(
        find.byKey(const ValueKey('visa-email')), 'maria@example.com');
    await tester.enterText(
        find.byKey(const ValueKey('visa-phone')), '+39 333 123 4567');
    for (final key in ['visa-dob', 'visa-passport-expiry', 'visa-arrival']) {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('visa-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Work').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('visa-submit')));
    await tester.pumpAndSettle();

    final json = fake.sent!.toJson();
    expect(json['passport_number'], 'YA1234567');
    expect(json['arrival_date'], '2026-12-14');
    expect(json['stay_days'], 14);
    expect(json['visa_type'], 'work');
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin attaches a PDF approval, but not one over 5 MB',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    XFile file(String name, int size) =>
        XFile.fromData(Uint8List(size), path: name);
    XFile? next;
    final fake = FakeVisas([visa(status: 'submitted_to_ministry')])
      ..answer = ApiResult.success(visa(status: 'approved'));
    await tester.pumpWidget(_app(
      AdminVisaScreen(
        create: () =>
            AdminVisaViewModel(visas: fake, pickPdf: () async => next),
      ),
      locale: const Locale('ar'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('visa-approve-3')));
    await tester.pumpAndSettle();
    final pick = find.byKey(const ValueKey('visa-pick-approval-pdf'));

    next = file('large.pdf', 5 * 1024 * 1024 + 1);
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.text('الملف أكبر من 5 ميغابايت.'), findsOneWidget);
    expect(find.text('large.pdf'), findsNothing);

    next = file('visa.pdf', 5 * 1024 * 1024);
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.text('الملف أكبر من 5 ميغابايت.'), findsNothing);
    expect(find.text('visa.pdf'), findsOneWidget);

    // Leaving the picker keeps the earlier choice.
    next = null;
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.text('visa.pdf'), findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('visa-confirm-upload-approval')));
    await tester.pumpAndSettle();
    expect(fake.sentDocument?.name, 'visa.pdf');
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin forwards to Ministry then uploads approval',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fake = FakeVisas()
      ..answer = ApiResult.success(
          visa(status: 'submitted_to_ministry', ministryRef: 'MOI-901'));
    await tester.pumpWidget(
        _app(AdminVisaScreen(create: () => AdminVisaViewModel(visas: fake))));
    await tester.pumpAndSettle();

    // Step 1: Forward to Ministry
    await tester.tap(find.byKey(const ValueKey('visa-send-ministry-3')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('visa-ministry-ref-input')), 'MOI-901');
    await tester
        .tap(find.byKey(const ValueKey('visa-confirm-ministry-submit')));
    await tester.pumpAndSettle();

    expect(fake.calls.last, ('ministry', 3, 'MOI-901'));
    expect(find.text('Submitted to Ministry'), findsOneWidget);
    expect(find.byKey(const ValueKey('visa-approve-3')), findsOneWidget);

    // Step 2: Upload Ministry approval
    fake.answer = ApiResult.success(visa(
      status: 'approved',
      ministryRef: 'MOI-901',
      code: 'SIM-TEST-CODE-0000-1111',
      docUrl: '/uploads/visa-approvals/test.png',
      docName: 'ministry-approval.png',
    ));
    await tester.tap(find.byKey(const ValueKey('visa-approve-3')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('visa-official-number-input')), 'LY-2026-99');
    await tester
        .tap(find.byKey(const ValueKey('visa-confirm-upload-approval')));
    await tester.pumpAndSettle();

    expect(fake.calls.last, ('approve', 3, 'LY-2026-99'));
    expect(find.text('SIM-TEST-CODE-0000-1111'), findsOneWidget);
    expect(find.text('ministry-approval.png'), findsOneWidget);
    expect(find.byKey(const ValueKey('visa-approve-3')), findsNothing);
  });

  testWidgets('admin rejects with a reason; a refusal of the server is shown',
      (tester) async {
    final fake = FakeVisas()..answer = ApiResult.failure('Not allowed');
    await tester.pumpWidget(
        _app(AdminVisaScreen(create: () => AdminVisaViewModel(visas: fake))));
    await tester.pumpAndSettle();
    for (final answer in [
      fake.answer,
      ApiResult.success(visa(status: 'rejected')),
    ]) {
      fake.answer = answer;
      await tester.tap(find.byKey(const ValueKey('visa-reject-3')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Unclear photo');
      await tester.tap(find.byKey(const ValueKey('visa-confirm-reject')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(fake.calls.last, ('reject', 3, 'Unclear photo'));
      if (answer.isFailure) expect(find.text('Not allowed'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    }
    expect(find.text('Rejected'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
