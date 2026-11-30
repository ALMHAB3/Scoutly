import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/visa/presentation/screens/admin_visa_screen.dart';
import 'package:scoutly/features/visa/presentation/screens/visa_apply_screen.dart';
import 'package:scoutly/features/visa/presentation/screens/visa_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/visa_application.dart';

Widget _app(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

VisaApplication _application({
  String status = 'pending',
  String? code,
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
      if (status == 'approved') ...{
        'visa_number': 'LY-EV-2026-ABC123',
        'valid_from': '2026-12-20',
        'valid_until': '2027-01-03',
        'esim_activation_code': code,
        'esim_plan': '20 GB internet + 100 local minutes',
      },
      'review_note': note,
    });

void main() {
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

    await tester.enterText(find.byKey(const ValueKey('visa-name')), 'Maria Rossi');
    await tester.enterText(
        find.byKey(const ValueKey('visa-nationality')), 'Italy');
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
    await tester.tap(find.text('Business'));
    await tester.tap(find.byKey(const ValueKey('visa-submit')));
    await tester.pumpAndSettle();

    expect(sent, isNotNull);
    final json = sent!.toJson();
    expect(json['passport_number'], 'YA1234567');
    expect(json['arrival_date'], '2026-12-14');
    expect(json['stay_days'], 14);
    expect(json['purpose'], 'business');
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin approval replaces the card with the issued visa',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var approved = false;
    await tester.pumpWidget(_app(AdminVisaScreen(
      loader: () async => ApiResult.success([_application()]),
      reviewer: (id, {required approve, note}) async {
        approved = approve && id == 3;
        return ApiResult.success(
            _application(status: 'approved', code: 'SIM-TEST-CODE-0000-1111'));
      },
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('visa-approve-3')));
    await tester.pumpAndSettle();

    expect(approved, isTrue);
    expect(find.text('SIM-TEST-CODE-0000-1111'), findsOneWidget);
    expect(find.byKey(const ValueKey('visa-approve-3')), findsNothing);
  });
}
