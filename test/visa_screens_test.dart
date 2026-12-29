import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/visa/presentation/screens/admin_visa_screen.dart';
import 'package:scoutly/features/visa/presentation/screens/visa_apply_screen.dart';
import 'package:scoutly/features/visa/presentation/screens/visa_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/visa_application.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

Widget _app(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

VisaApplication _application({
  String status = 'pending',
  String? ministryRef,
  String? code,
  String? docUrl,
  String? docName,
  String? note,
}) =>
    VisaApplication.fromJson({
      'id': 3,
      'reference': 'LYV-ABCDEFGH',
      'full_name': 'Maria Rossi',
      'nationality': 'Italy',
      'passport_number': 'YA1234567',
      'passport_expiry': '2030-01-01',
      'date_of_birth': '1990-04-12',
      'email': 'maria@example.com',
      'phone': '+39 333 123 4567',
      'arrival_date': '2026-12-20',
      'stay_days': 14,
      'purpose': 'tourism',
      'status': status,
      if (ministryRef != null) 'ministry_reference': ministryRef,
      if (status == 'approved') ...{
        'visa_number': 'LY-EV-2026-ABC123',
        'valid_from': '2026-12-20',
        'valid_until': '2027-01-03',
        'esim_activation_code': code,
        'esim_plan': '20 GB internet + 100 local minutes',
        if (docUrl != null) 'approval_document_url': docUrl,
        if (docName != null) 'approval_document_name': docName,
      },
      'review_note': note,
    });

void main() {
  for (final (name, bytes, failure) in [
    ('image', _png, false),
    ('unavailable document', Uint8List(0), true),
  ]) {
    testWidgets('opens the approval document through the API: $name',
        (tester) async {
      final asked = <String>[];
      await tester.pumpWidget(_app(Scaffold(
        body: SingleChildScrollView(
          child: VisaApplicationCard(
            application: _application(
              status: 'approved',
              docUrl: '/visa/applications/3/document',
              docName: 'visa.png',
            ),
            documentLoader: (url) async {
              asked.add(url);
              return failure
                  ? ApiResult.failure('Not available')
                  : ApiResult.success(bytes);
            },
          ),
        ),
      )));
      await tester.tap(find.byKey(const ValueKey('visa-open-approval-doc')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(asked, ['/visa/applications/3/document']);
      expect(find.byKey(const ValueKey('visa-document-image')),
          failure ? findsNothing : findsOneWidget);
      expect(
          find.text('Not available'), failure ? findsOneWidget : findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('approved visa shows the visa number and the SIM code',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(VisaScreen(
      loader: () async => ApiResult.success([
        _application(status: 'approved', code: 'SIM-ABCD-EFGH-JKLM-NPQR'),
      ]),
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
      VisaScreen(loader: () async => ApiResult.success([_application()])),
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
    VisaApplicationRequest? sent;
    await tester.pumpWidget(_app(VisaApplyScreen(
      clock: () => DateTime(2026, 11, 30),
      submitter: (request) async {
        sent = request;
        return ApiResult.success(_application());
      },
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('visa-submit')));
    await tester.pumpAndSettle();
    expect(sent, isNull);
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

    expect(sent, isNotNull);
    final json = sent!.toJson();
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
    XFile? sent;
    await tester.pumpWidget(_app(
      AdminVisaScreen(
        loader: () async =>
            ApiResult.success([_application(status: 'submitted_to_ministry')]),
        pickPdf: () async => next,
        reviewer: (id,
            {required approve, note, visaNumber, approvalDocument}) async {
          sent = approvalDocument;
          return ApiResult.success(_application(status: 'approved'));
        },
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
    expect(sent?.name, 'visa.pdf');
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin forwards to Ministry then uploads approval',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? sentMinistryRef;
    String? approvedVisaNumber;
    await tester.pumpWidget(_app(AdminVisaScreen(
      loader: () async => ApiResult.success([_application()]),
      ministrySubmitter: (id, {ministryReference}) async {
        sentMinistryRef = ministryReference;
        return ApiResult.success(_application(
          status: 'submitted_to_ministry',
          ministryRef: ministryReference,
        ));
      },
      reviewer: (id,
          {required approve, note, visaNumber, approvalDocument}) async {
        approvedVisaNumber = visaNumber;
        return ApiResult.success(_application(
          status: 'approved',
          ministryRef: sentMinistryRef,
          code: 'SIM-TEST-CODE-0000-1111',
          docUrl: '/uploads/visa-approvals/test.png',
          docName: 'ministry-approval.png',
        ));
      },
    )));
    await tester.pumpAndSettle();

    // Step 1: Forward to Ministry
    await tester.tap(find.byKey(const ValueKey('visa-send-ministry-3')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('visa-ministry-ref-input')), 'MOI-901');
    await tester
        .tap(find.byKey(const ValueKey('visa-confirm-ministry-submit')));
    await tester.pumpAndSettle();

    expect(sentMinistryRef, 'MOI-901');
    expect(find.text('Submitted to Ministry'), findsOneWidget);
    expect(find.byKey(const ValueKey('visa-approve-3')), findsOneWidget);

    // Step 2: Upload Ministry approval
    await tester.tap(find.byKey(const ValueKey('visa-approve-3')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('visa-official-number-input')), 'LY-2026-99');
    await tester
        .tap(find.byKey(const ValueKey('visa-confirm-upload-approval')));
    await tester.pumpAndSettle();

    expect(approvedVisaNumber, 'LY-2026-99');
    expect(find.text('SIM-TEST-CODE-0000-1111'), findsOneWidget);
    expect(find.text('ministry-approval.png'), findsOneWidget);
    expect(find.byKey(const ValueKey('visa-approve-3')), findsNothing);
  });
}
